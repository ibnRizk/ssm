# SSM API changes – 12/12/2026 (amended 13/12/2026)

For the customer app developer. Production API: `https://api.ssm-sa.com/api/v1`.

> **Important:** saved addresses are intentionally removed. This amendment is not backward compatible for `/customer/address/*`: remove Saved Addresses from Profile, remove the checkout address selector/onboarding popup, and use a fresh current map pin for every delivery order. Old saved-address URLs return `410 saved_addresses_removed`.

The Postman collection for these changes is `SSM_DEC_12_2026_CHANGES.postman_collection.json` (in this folder). It includes an explicit 410 regression check for the removed saved-address API.
## Summary

| # | Endpoint | Type | Does the app need to change? |
|---|---|---|---|
| 1 | `POST /auth/sign-up`, `POST /auth/login` | Fix: guest cart merged into the account | No. The app already sends `guest_id`. |
| 2 | `/customer/address/*` | Removed | Yes. Remove Saved Addresses from Profile and Checkout; old builds receive `410 saved_addresses_removed`. |
| 3 | `POST /customer/checkout/current-location` | Current-location checkout | Yes. Use it for every delivery order. |
| 4 | `POST /customer/order/quote` | Changed values + new fields | No (optional new fields). |
| 5 | `GET /customer/c2c-parcels/categories` | New | Recommended: show parcel type names from the server. |
| 6 | `POST /customer/c2c-parcels` | Fewer required fields | Optional: shorten the send-parcel screen. |
| 7 | `GET /config/map-search` | Already available | Use it in every location picker. |
| 8 | Pharmacy prescription flow | Confirmed: no product catalogue is required | Yes: pharmacy app uses the prescription/quote flow, then the normal merchant delivery states. |

Amounts now have **2 decimal places** everywhere (admin setting "Digit after decimal point" = 2). Before, 11.50 could be saved as 12.

---

## 1. Cart items are kept after sign-up (fix)

**Problem:** a guest added items to the cart, was asked to log in at checkout, created a new account, and found the cart empty. `POST /auth/sign-up` ignored `guest_id`. Login (password, OTP, Google/Apple) already moved the guest cart.

**Now:** `POST /auth/sign-up` with `guest_id` moves the guest cart to the new account, the same way login does. The request and response are unchanged.

```json
{ "name": "Ahmed Ali", "phone": "+9665XXXXXXXX", "password": "********", "guest_id": 19 }
```

**How the guest cart is combined with the account's cart** (login and sign-up, all methods). This is the same idea as Amazon / noon, adapted to "one store per order":

| Case | Result |
|---|---|
| The account has no cart | The guest items move to the account |
| Same product with the same options in both | One line, quantities added together (1 + 2 = 3) |
| Different products from the same store | All kept |
| Same product with different options (size, add-ons) | Separate lines |
| The account's cart is from **another store** in the same section | The guest cart (the latest choice) replaces it, because `order/place` accepts items from one store only |
| The account has items in another section (e.g. pharmacy) | Untouched |

Before, the whole account cart was deleted whenever the guest had any item.

Using the current location never deletes the cart.

---

## 2. Saved addresses removed (Profile + Checkout)

The customer app no longer has an address book. Remove the **Saved Addresses** section from Profile and do not show a saved-address selector or address onboarding popup in Checkout.

For every delivery order, the app must ask for a fresh map pin / current GPS location and use:

`POST /customer/checkout/current-location`

The legacy endpoints below are intentionally unavailable and return **HTTP 410**:

- `GET /customer/address/list`
- `POST /customer/address/add`
- `PUT /customer/address/update/{id}`
- `DELETE /customer/address/delete?address_id=...`
- `GET|POST /customer/address/onboarding`

```json
{
  "errors": [{
    "code": "saved_addresses_removed",
    "message": "Saved addresses are no longer available. Send the current location with the order instead."
  }]
}
```

Existing `customer_addresses` rows are retained privately for historical orders only. They are not returned to the customer app and must not be used for a new order.

The same rule applies to a pharmacy request: do not send `customer_address_id`. Send its one-time `delivery_address`, `latitude`, and `longitude`; all three are now required.

---

## 3. Checkout: current location only

`POST /customer/checkout/current-location` (customer token)

```json
{ "store_id": 26, "latitude": 21.2215, "longitude": 41.6279, "order_type": "delivery" }
```

`order_type` is optional (default `delivery`).

```json
{
  "deliverable": true,
  "store_id": 26,
  "zone_id": 2,
  "address": "السلام, تربة, منطقة مكة المكرمة",
  "latitude": 21.2215,
  "longitude": 41.6279,
  "distance_km": 2.986,
  "distance_source": "road",
  "delivery_charge": 11.5,
  "currency": "SAR",
  "order_address": {
    "address_type": "current_location",
    "address": "السلام, تربة, منطقة مكة المكرمة",
    "latitude": "21.2215",
    "longitude": "41.6279",
    "contact_person_name": "Ahmed Ali",
    "contact_person_number": "+9665XXXXXXXX",
    "distance": 2.986
  }
}
```

- **Coverage check:** the server checks that the point is inside the store's zone (the same check as `order/place`).
- **Distance:** road distance from the store (OSRM, free). If routing is unavailable it falls back to a straight line, and `distance_source` is `straight_line`.
- **`delivery_charge`:** before coupons, subscription and loyalty. `order/quote` applies those.
- **No profile storage:** this endpoint never saves the location.

**How to use it:**
1. The customer picks "My current location": get GPS, call this endpoint, show `address`.
2. Call `order/quote` with `distance` = `order_address.distance`.
3. Call `order/place` with the `order_address` fields (`address`, `latitude`, `longitude`, `address_type`, `contact_person_name`, `contact_person_number`, `distance`).

`order/place` uses only the one-time address sent with it. Merchant and admin see the address type `current_location`.

| Error | Status | `errors[0].code` |
|---|---|---|
| Outside the store's zone | 422 (+ `deliverable: false`, `address`) | `coordinates` |
| Store not found | 404 | `store_not_found` |
| Missing field | 422 | the field name |

---

## 4. `POST /customer/order/quote` (checkout summary)

**The total now always equals what `order/place` saves.** Before, it ignored product discounts, store discounts, flash sales and the new-customer discount, so with a 10% discount the summary showed 109 and the saved order was 100.05.

The quote now uses the same calculation as `order/place`:
- the current item price (and variation, add-ons and B2B contract price);
- item, store and flash-sale discounts;
- the coupon, applied after those discounts;
- the new-customer first-order discount;
- the store tax;
- the delivery fee (same code as `checkout/current-location`), vehicle extra charge, zone surcharge, admin free delivery, subscription and loyalty;
- service charge, tips and extra packaging.

**Request:** unchanged, plus two optional fields:

| Field | Notes |
|---|---|
| `dm_tips` | The tip the customer chose. Added to `total` only when tips are enabled by the admin. |
| `extra_packaging_amount` | Send `> 0` if the customer ticked extra packaging. |

**Response:** all old keys are kept. New keys:

```json
{
  "subtotal": 97.5,
  "tax": 0,
  "discounts": { "coupon": 0, "delivery": 0, "product": 8.95, "first_order": 0 },
  "original_delivery_charge": 11.5,
  "delivery_charge": 11.5,
  "additional_charge": 0,
  "dm_tips": 0,
  "extra_packaging_amount": 0,
  "minimum_order": 0,
  "below_minimum_order": false,
  "unavailable_cart_ids": [],
  "total": 100.05,
  "cart_lines": 2
}
```

- `subtotal` = item prices + add-ons, **before** discounts.
- `discounts.product` = item/store/flash-sale discounts; `discounts.first_order` = new-customer discount.
- `below_minimum_order: true` → `order/place` will refuse the order; show "minimum order is `minimum_order`".
- `unavailable_cart_ids` → cart lines whose item is no longer available; remove them before placing the order.
- **Send `total` as `order_amount`** in `order/place`.

---

## 5. Parcel types from the server

`GET /customer/c2c-parcels/categories`. No login; send `X-localization: ar|en`.

```json
{ "data": [
  { "key": "documents", "name": "مستندات", "name_ar": "مستندات", "name_en": "Documents", "extra_fee": 0, "is_fragile": false },
  { "key": "fragile", "name": "زجاج / قابل للكسر", "name_ar": "زجاج / قابل للكسر", "name_en": "Glass / Fragile", "extra_fee": 8, "is_fragile": true }
]}
```

- Show `name`, send `key`. The key values did not change.
- "هش" is now "زجاج / قابل للكسر".
- Parcel responses also include `category_label` next to `category`.

---

## 6. Shorter send-parcel screen

`POST /customer/c2c-parcels`. All old fields are still accepted. These are now **optional**:

| Field | If not sent |
|---|---|
| `sender_name` | Customer's name from the profile |
| `sender_phone` | Customer's phone |
| `sender_address` | Filled from the pickup pin |
| `recipient_address` | Filled from the delivery pin |
| `title` | e.g. "طرد - زجاج / قابل للكسر" |
| building / floor / apartment / notes / description | Empty |

**Still required:**
- the two pins (`sender_latitude/longitude`, `recipient_latitude/longitude`);
- `recipient_name`, `recipient_phone`;
- `category`, `weight_kg`;
- `prohibited_items_acknowledged`;
- `images` (at least one);
- the `Idempotency-Key` header.

The "detailed address" boxes can be removed or made optional.

---

## 7. Map search (free, no Google key)

For every location picker (address popup, current location, parcel pins):

- `GET /config/map-search?search_text=المنصورة&language=ar` returns results that each have `latitude`/`longitude`. Move the map there.
- Or the Google-style pair: `GET /config/place-api-autocomplete?search_text=...`, then `GET /config/place-api-details?placeid=...`.

More details: `SSM_MAPS_MOBILE_API.md`.

---

## 8. Pharmacy prescriptions — no catalogue required

**A pharmacy does not have to add any products.** A prescription request is not a cart and does not read the pharmacy catalogue. The customer selects a pharmacy, uploads a prescription image (optional), adds a note (optional), and sends a one-time delivery pin. The pharmacy enters the actual medicine price and summary after checking the prescription.

### Exact operational sequence

1. Customer submits: `POST /customer/pharmacy-requests` (`multipart/form-data`). Required: `pharmacy_store_id`, `delivery_address`, `latitude`, `longitude`. Optional: `prescription`, `request_text`, recipient name/phone. Do **not** send products, cart items, or `customer_address_id`.
2. Pharmacy reads: `GET /vendor/pharmacy-requests`, `GET /vendor/pharmacy-requests/{id}`, and `GET /vendor/pharmacy-requests/{id}/prescription`.
3. Pharmacy quotes: `POST /vendor/pharmacy-requests/{id}/price` with `medicine_amount`, `medicine_summary`, and optional `pharmacy_note`. The request becomes `quoted`; no delivery order exists yet.
4. Customer decides: `POST /customer/pharmacy-requests/{id}/accept-quote` creates the COD delivery order and returns `order_id`; `POST /customer/pharmacy-requests/{id}/reject-quote` rejects it.
5. Pharmacy buys/prepares the medicine then calls, with that `order_id`, `POST /vendor/orders/{order_id}/start-preparing` and `POST /vendor/orders/{order_id}/ready-for-pickup`.
6. `ready-for-pickup` intentionally starts normal driver dispatch. The nearest eligible online driver receives it through `GET /delivery-man/active-offer` and accepts through `POST /delivery-man/offers/{assignment_id}/accept`; the usual pickup, out-for-delivery and complete calls follow.

### Same person using Pharmacy and Driver apps

Supported as two roles/accounts on one device: use the pharmacy merchant token to quote/prepare/mark ready, then the approved online driver token to accept the driver offer. Dispatch is deliberately the normal nearest-eligible-driver selection, not a forced assignment to the pharmacy owner. That person can take it if eligible and receives the offer; guaranteed self-assignment needs a separate merchant-to-driver linking feature.

---
## Running the collection

```bash
cd docs/postman
npx newman run SSM_DEC_12_2026_CHANGES.postman_collection.json --working-dir . \
  --env-var customer_phone=+20XXXXXXXXXX --env-var customer_password=********
```

- **Credentials:** pass them as environment variables and never save them in the file.
- **Defaults:** production, store 26 (Turbah, zone 2).
- **Test data:** folders 1, 3 and 4 create a test account, an order and a parcel, and delete or cancel them at the end.
