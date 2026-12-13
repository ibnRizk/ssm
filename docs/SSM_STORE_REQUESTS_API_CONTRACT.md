# API request: store requests (Supermarket, Sweets, Vegetables, Fruits)

**From:** customer app (`ssm_user`) · **Date:** 13/12/2026 · **Status:** built by the backend (Postman `SSM_STORE_REQUESTS_API_2026-12-13`); implemented in the customer app — see section 8

## What the customer app needs

In four store types (Supermarket, Sweets, Vegetables, Fruits), the customer no longer browses products. They pick a store, then write what they want (text or a list), attach a photo, or both. The merchant replies with a price, and the customer accepts or rejects it. Accepting creates a normal cash-on-delivery order, and normal driver dispatch follows.

This is the same flow as the pharmacy prescription flow of 12/12/2026 (`/customer/pharmacy-requests`). Please reuse it as much as possible. The app already parses those responses, so **the same field names and statuses keep the app change small.**

Saved addresses are removed: like pharmacy, every request carries its own one-time delivery pin.

---

## 1. Mark which store types use requests

`GET /categories` (existing). Add one field to each category:

```json
{ "id": 4, "name": "سوبر ماركت", "name_ar": "سوبر ماركت", "name_en": "Supermarket",
  "image_full_url": "...", "ordering_mode": "request" }
```

| Value | Meaning |
|---|---|
| `"catalog"` | Default. Customers browse products and use the cart (today's behaviour). |
| `"request"` | Customers send a request and the merchant quotes it. |

- The admin sets this per category. The app must not hard-code category ids: today the pharmacy id `3` is hard-coded, and we want to stop doing that.
- Please also send `"ordering_mode": "request"` for the pharmacy category. Then all five store types can use one code path later.
- Also send it on each store in `GET /categories/stores/{id}` and `GET /stores/details/{id}`, so a store opened from search or a banner is routed correctly.

## 2. Customer endpoints

All of them take the customer bearer token. Guests are refused with `401`, and the app asks them to sign in first. The base is `/api/v1`.

### 2.1 Submit a request

`POST /customer/store-requests` (`multipart/form-data`)

| Field | Required | Notes |
|---|---|---|
| `store_id` | yes | An active store whose category has `ordering_mode = request` and which covers the pin's zone. |
| `request_text` | one of the two | Free text or a list, ≤ 2000 characters. |
| `images[]` | one of the two | 1–3 photos, jpg/png/webp, ≤ 10 MB each. |
| `delivery_address` | yes | Text of the one-time pin. |
| `latitude`, `longitude` | yes | One-time pin. Must be inside the store's zone. |
| `recipient_name`, `recipient_phone` | no | Default: the customer's profile name and phone. |
| `delivery_note` | no | ≤ 500 characters. |

Header: `Idempotency-Key: <uuid>`. The same key with the same body returns the same request and never creates a second one.

**201**

```json
{
  "store_request": { "id": 51, "status": "pending", "store": { "id": 26, "name": "...", "category_id": 4 } },
  "warning": "The final price depends on what the store has available."
}
```

### 2.2 Read one request

`GET /customer/store-requests/{id}`. Returns 404 for a request that isn't this customer's.

```json
{
  "store_request": {
    "id": 51,
    "status": "quoted",
    "status_label": { "ar": "تم التسعير", "en": "Quoted" },
    "store": { "id": 26, "name": "...", "logo_full_url": "..." },
    "request_text": "2 kg tomatoes, 1 kg cucumber",
    "images_count": 1,
    "quote_summary": "2 kg tomatoes 12.00, 1 kg cucumber 6.50",
    "merchant_note": "Cucumber replaced by local variety",
    "rejection_reason": null,
    "items_amount": 18.5,
    "delivery_fee": 11.5,
    "total_amount": 30.0,
    "currency": "SAR",
    "quote_expires_at": "2026-12-14T10:30:00+03:00",
    "delivery_address": "...",
    "latitude": "21.2215",
    "longitude": "41.6279",
    "order_id": null,
    "created_at": "2026-12-13T09:30:00+03:00"
  }
}
```

- `total_amount` is exactly the amount the order is created with (2 decimals).
- `delivery_fee` uses the same calculation as `POST /customer/checkout/current-location` (road distance, zone surcharge, subscription and loyalty).

### 2.3 Request photos

`GET /customer/store-requests/{id}/images/{index}`: the image bytes, bearer only. The images are private, so please don't return public URLs.

### 2.4 Accept / reject the quote

- `POST /customer/store-requests/{id}/accept-quote`, with `Idempotency-Key`. Creates the COD delivery order.
  **200** `{ "order_id": 9123, "total": 30.0 }`
- `POST /customer/store-requests/{id}/reject-quote`. Body: optional `{ "reason": "..." }`. **200**

Both answer **422** `store_request_quote_not_actionable` when the request isn't `quoted` any more (already answered, expired, cancelled).

### 2.5 Cancel before it's quoted

`POST /customer/store-requests/{id}/cancel`. Allowed only while the status is `pending`; otherwise **422** `store_request_not_cancellable`.

### 2.6 My Orders

In the existing orders feed (`orders`, `pharmacy_requests`, `parcels`, `feed`), add the entries with `"type": "store_request"`. The fields are the same as the `pharmacy_request` entries (`id`, `title`, `reference`, `status`, `status_label`, `is_current`, `amount`, `currency`, `created_at`, `details_path`).

## 3. Statuses

Please use exactly these values for `status`:

| Status | Meaning | Customer can |
|---|---|---|
| `pending` | Sent, the store hasn't priced it | cancel |
| `quoted` | Priced, waiting for the customer | accept / reject |
| `accepted` | Accepted, `order_id` set | track the order |
| `rejected` | The store declined (`rejection_reason`) | — |
| `declined` | The customer rejected the quote | — |
| `cancelled` | Cancelled by the customer, or the quote expired | — |

## 4. Merchant (vendor app) endpoints

These mirror the pharmacy vendor endpoints:

- `GET /vendor/store-requests`, `GET /vendor/store-requests/{id}`, `GET /vendor/store-requests/{id}/images/{index}`
- `POST /vendor/store-requests/{id}/price` with `items_amount`, `quote_summary`, and optional `merchant_note` and `quote_valid_minutes` (default 60). The status becomes `quoted`, and no order exists yet.
- `POST /vendor/store-requests/{id}/reject` with `reason`.
- After acceptance: the existing `POST /vendor/orders/{order_id}/start-preparing` and `ready-for-pickup`, then normal nearest-driver dispatch.

## 5. Notifications

Push and realtime (the same channel as pharmacy), with `entity_type: "store_request"` and `entity_id`:

| `type` | When |
|---|---|
| `ssm.store_request.quoted` | The merchant priced it |
| `ssm.store_request.rejected` | The merchant declined it |
| `ssm.store_request.expired` | The quote expired |

## 6. Errors

The body is always `{"errors":[{"code","message"}]}`, with a localized `message` (`X-localization`).

| Case | Status | `code` |
|---|---|---|
| Store not found / inactive | 404 | `store_not_found` |
| Store's category isn't `request` | 422 | `store_not_request_based` |
| Pin outside the store's zone | 422 | `coordinates` |
| Neither text nor image | 422 | `request_content_required` |
| Image too large or wrong type | 422 | `images` |
| Missing field | 422 | the field name |
| Quote not actionable | 422 | `store_request_quote_not_actionable` |
| Too many open requests (suggest 5 pending per customer) | 429 | `too_many_requests` |

## 7. Postman

Please add a folder to the Postman collection like folder 6 (pharmacy): submit → merchant price → customer accept → start preparing → ready for pickup. Also cover: an outside-zone pin (422), a catalogue store (422 `store_not_request_based`), and a double accept (422).

## 8. Customer app status (13/12/2026) and open points

The customer app now implements this flow: request form (text, up to 3 photos, one-time delivery pin, optional recipient and note), request details (status, quote, accept / reject while `quoted`, cancel while `pending`), "My Orders" entries with `type: "store_request"`, and notifications `ssm.store_request.*`.

Checked on production (read-only): every endpoint exists, and `GET /categories` sends `ordering_mode`. Please confirm or fix these points before release:

| # | Point | What the app does now | Needed from the backend |
|---|---|---|---|
| 1 | Supermarket (2), Fruits & Vegetables (5), Sweets (6) are still `"ordering_mode": "catalog"` | Shows their catalogue, as today | Switch them to `request` in the admin panel when ready |
| 2 | The photo field is `images` in Postman, `images[]` in this contract | Sends each photo as `images[]` | Confirm that `images[]` (1–3 files) is accepted |
| 3 | Postman has no example responses | Reads the shapes in sections 2.1–2.4, leniently | Send one real response each for submit (201), `GET /customer/store-requests/{id}` and accept-quote |
| 4 | `GET /customer/store-requests/{id}` is not in Postman | Uses it for the details screen | Confirm it exists and matches section 2.2 |
| 5 | Postman's accept-quote has no `Idempotency-Key` | Sends one anyway | Confirm it is honoured (a double tap must never create two orders) |
| 6 | Stores carry `ssm_store_category_id` but no `ordering_mode` | Stores opened from a category list or the home stores list go to the right flow; a store opened from search or a banner still opens its catalogue | Add `ordering_mode` to store payloads (section 1) |
| 7 | Orders feed | Opens `type: "store_request"` entries in the new screen | Confirm the feed returns them with `id` or `details_path` |
