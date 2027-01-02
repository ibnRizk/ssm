/// Central endpoint registry — paths only.
///
/// The host comes from `AppEnv.baseUrl` (see `.env`) and is applied once as
/// `Dio.options.baseUrl`, so never put a full URL here.
///
/// Example:
/// ```dart
/// abstract class ApiEndpoints {
///   static const String login = '/api/v1/auth/login';
///   static const String users = '/api/v1/users';
///   static String userById(int id) => '$users/$id';
/// }
/// ```
abstract class ApiEndpoints {
  static const String _v1 = '/api/v1';

  // --- App config (public) ---
  static const String customerConfig = '$_v1/config/customer';

  /// The platform's business settings; `digital_payment` is the admin's
  /// online-payment switch.
  static const String businessConfig = '$_v1/config';

  // --- Maps (public server-side proxies to Google) ---
  // They answer Google's own body — an error included, with HTTP 200 —
  // so a usable result is judged by its content, not the status. Until
  // the admin sets `map_api_key_server`, every one of them fails.

  /// `search_text`; answers Places (New) `suggestions` (or legacy
  /// `predictions`).
  static const String placeAutocomplete = '$_v1/config/place-api-autocomplete';

  /// `search_text`, `language`; the server's own (free) search — answers
  /// `{ data: [ { place_id, title, address, full_text, latitude,
  /// longitude } ] }`, each result already located. Preferred over
  /// [placeAutocomplete], which needs the Google server key.
  static const String mapSearch = '$_v1/config/map-search';

  /// `placeid`; answers the place with its `location`.
  static const String placeDetails = '$_v1/config/place-api-details';

  /// `lat`, `lng`; answers Geocoding `results`.
  static const String geocode = '$_v1/config/geocode-api';

  /// `origin_lat`, `origin_lng`, `destination_lat`, `destination_lng`;
  /// answers `routes` with an encoded polyline.
  static const String directions = '$_v1/config/direction-api';

  // --- Auth ---
  static const String login = '$_v1/auth/login';
  static const String signUp = '$_v1/auth/sign-up';

  /// Password recovery: request an OTP, verify it, then set the password.
  static const String forgotPassword = '$_v1/auth/forgot-password';
  static const String verifyResetToken = '$_v1/auth/verify-token';
  static const String resetPassword = '$_v1/auth/reset-password';

  // --- Guest mode ---
  /// Starts a guest session: answers `guest_id`, a one-time `guest_token`
  /// and `expires_at`. Browsing needs none of it — only guest cart and
  /// order calls do (see [isGuestScoped]).
  static const String guestSession = '$_v1/auth/guest/request';

  /// The paths a guest reaches with `guest_id` + `X-Guest-Token` instead of
  /// a bearer token: the cart, checkout, and the guest's own orders.
  static const List<String> _guestScopedPrefixes = <String>[
    '$_v1/customer/cart/',
    '$_v1/customer/order/',
    '$_v1/customer/orders/',
  ];

  /// An order's chat needs an account, though it sits under a guest path.
  static bool isGuestScoped(String path) =>
      _guestScopedPrefixes.any(path.startsWith) && !path.contains('/messages');

  // --- Customer ---
  static const String customerInfo = '$_v1/customer/info';
  static const String updateProfile = '$_v1/customer/update-profile';

  /// Refused with HTTP 203 (`on-going`) while an order is in progress.
  static const String removeAccount = '$_v1/customer/remove-account';

  // --- Order chat with the store ---
  /// GET with `after_id` / `before_id` / `limit` (1-100); POST multipart
  /// `body` and/or `image`, 30 a minute. Writing to a closed chat is a 409
  /// `chat_closed`.
  static String orderMessages(int orderId) =>
      '$_v1/customer/orders/$orderId/messages';

  /// The photo's bytes; needs the bearer token.
  static String orderMessageImage(int orderId, int messageId) =>
      '${orderMessages(orderId)}/$messageId/image';

  // --- Push (one device per customer) ---
  /// A PUT with `cm_firebase_token` in the body, after sign-in.
  static const String fcmToken = '$_v1/customer/cm-firebase-token';

  /// Stops pushes to this device. There is no logout route: call this, then
  /// drop the bearer token locally.
  static const String removeFcmToken = '$_v1/customer/remove-fcm-token';

  // --- Notifications inbox ---
  /// Laravel resource pagination (`data`, `links`, `meta`); `per_page` 1-50,
  /// `status` all|read|unread.
  static const String notifications = '$_v1/customer/notifications';
  static const String notificationsUnreadCount = '$notifications/unread-count';
  static const String notificationsReadAll = '$notifications/read-all';

  /// A PATCH.
  static String notificationRead(String id) => '$notifications/$id/read';

  // --- Realtime ---
  /// Signs a private-channel subscription for the bearer token's customer.
  /// The API guide writes it as `POST /broadcasting/auth` next to paths that
  /// are all relative to `/api/v1`, so it's taken as relative too — if the
  /// server registered `Broadcast::routes()` without the prefix, drop
  /// `$_v1` here.
  static const String broadcastingAuth = '$_v1/broadcasting/auth';

  // --- Loyalty ---
  static const String loyalty = '$_v1/customer/loyalty';
  static const String loyaltyHistory = '$_v1/customer/loyalty/history';

  // Saved addresses (`/customer/address/*`) were removed: the server
  // answers 410 `saved_addresses_removed`. Every delivery carries its own
  // one-time location instead — see [checkoutCurrentLocation].

  // --- Parcels ---
  static const String parcels = '$_v1/customer/parcels';
  static String parcel(int parcelId) => '$parcels/$parcelId';
  static String parcelLocation(int parcelId) => '$parcels/$parcelId/location';

  /// Same contract as [deliveryOtpRequest]: only while the parcel is out
  /// for delivery (otherwise 409 `otp-not-available`); requesting again
  /// invalidates the previous code.
  static String parcelDeliveryOtpRequest(int parcelId) =>
      '$parcels/$parcelId/delivery-otp/request';

  // --- Customer-to-customer (door-to-door) parcels ---
  static const String c2cParcels = '$_v1/customer/c2c-parcels';

  /// Parcel types with their localized names and extra fees; no login.
  static const String c2cParcelCategories = '$c2cParcels/categories';

  /// Prices a parcel and applies the best eligible parcel plan; answers a
  /// `quote_token` that holds the price for 15 minutes.
  static const String c2cParcelQuote = '$c2cParcels/quote';

  /// Takes the zone as the `zone_id` query parameter. Separate from
  /// [subscriptionPlans] — parcel plans never cover store orders.
  static const String c2cParcelSubscriptionPlans =
      '$c2cParcels/subscription-plans';
  static const String c2cParcelSubscriptions = '$c2cParcels/subscriptions';

  /// Parcels sent to the customer (matched by account or verified phone).
  static const String c2cParcelsReceived = '$c2cParcels/recipient';
  static String c2cParcel(int parcelId) => '$c2cParcels/$parcelId';
  static String c2cParcelTracking(int parcelId) =>
      '${c2cParcel(parcelId)}/tracking';
  static String c2cParcelCancel(int parcelId) =>
      '${c2cParcel(parcelId)}/cancel';
  static String c2cParcelRetryDispatch(int parcelId) =>
      '${c2cParcel(parcelId)}/retry-dispatch';

  /// The delivery code — or, while returning, the sender's return code.
  static String c2cParcelOtpRequest(int parcelId) =>
      '${c2cParcel(parcelId)}/delivery-otp/request';
  static String c2cParcelSupport(int parcelId) =>
      '${c2cParcel(parcelId)}/support';

  // --- Zones ---
  static const String zoneList = '$_v1/zone/list';

  /// The zones covering the `lat` / `lng` query parameters.
  static const String zoneAt = '$_v1/config/get-zone-id';

  // --- Catalog (need the `zoneId` / `moduleId` headers) ---
  static const String categories = '$_v1/categories';

  /// The stores of one store type; paged like [allStores].
  static String categoryStores(int categoryId) =>
      '$categories/stores/$categoryId';

  /// `offset` is a 1-based page number, not a row offset.
  static const String allStores = '$_v1/stores/get-stores/all';
  static const String searchStores = '$_v1/stores/search';
  static String storeDetails(int storeId) => '$_v1/stores/details/$storeId';

  /// Home banners. Paged by `page` (1-based) and `limit`, not `offset`.
  static const String featuredPromotions = '$_v1/stores/featured-promotions';

  /// Filtered by the `store_id` / `category_id` query parameters.
  static const String latestItems = '$_v1/items/latest';

  // --- Cart (needs the zone headers) ---
  static const String cartList = '$_v1/customer/cart/list';
  static const String cartAdd = '$_v1/customer/cart/add';
  static const String cartUpdate = '$_v1/customer/cart/update';

  /// A DELETE whose `cart_id` goes in the JSON body.
  static const String cartRemoveItem = '$_v1/customer/cart/remove-item';

  // --- Checkout ---
  /// Checks a one-time delivery pin for a store: zone coverage, the
  /// address in words, road distance and delivery fee. Saves nothing.
  static const String checkoutCurrentLocation =
      '$_v1/customer/checkout/current-location';

  // --- Orders (need the zone headers) ---
  /// The authoritative price breakdown, before placing.
  static const String orderQuote = '$_v1/customer/order/quote';

  /// Takes an `Idempotency-Key` header — one per checkout attempt.
  static const String orderPlace = '$_v1/customer/order/place';

  /// Paginated like the store list: `offset` is a 1-based page number.
  static const String runningOrders = '$_v1/customer/order/running-orders';
  static const String orderHistory = '$_v1/customer/order/list';

  /// Legacy shapes; both take the id as the `order_id` query parameter.
  static const String orderDetails = '$_v1/customer/order/details';
  static const String orderTrack = '$_v1/customer/order/track';

  /// A PUT with `order_id` and `reason` in the body; pending orders only.
  static const String orderCancel = '$_v1/customer/order/cancel';

  /// The SSM shape, with the canonical `ssm_status`.
  static String orderTracking(int orderId) =>
      '$_v1/customer/orders/$orderId/tracking';
  static String deliveryOtpRequest(int orderId) =>
      '$_v1/customer/orders/$orderId/delivery-otp/request';

  // --- Pharmacy requests ---
  /// Multipart: the prescription image travels as the `prescription` file.
  static const String pharmacyRequests = '$_v1/customer/pharmacy-requests';
  static String pharmacyRequest(int requestId) =>
      '$pharmacyRequests/$requestId';

  /// The prescription image itself (a byte stream, bearer only).
  static String pharmacyRequestPrescription(int requestId) =>
      '${pharmacyRequest(requestId)}/prescription';


  // --- Store requests (categories with `ordering_mode = request`) ---
  /// POST multipart (photos as `images[]`, `Idempotency-Key` header);
  /// GET lists the customer's requests.
  static const String storeRequests = '$_v1/customer/store-requests';
  static String storeRequest(int requestId) => '$storeRequests/$requestId';

  /// One attached photo (a byte stream, bearer only); [index] is 0-based.
  static String storeRequestImage(int requestId, int index) =>
      '${storeRequest(requestId)}/images/$index';

  /// Only while quoted; anything else is a 422
  /// `store_request_quote_not_actionable`. Accepting answers the new
  /// order's `order_id` and `total`.
  static String storeRequestAcceptQuote(int requestId) =>
      '${storeRequest(requestId)}/accept-quote';
  static String storeRequestRejectQuote(int requestId) =>
      '${storeRequest(requestId)}/reject-quote';

  /// Only while pending; else 422 `store_request_not_cancellable`.
  static String storeRequestCancel(int requestId) =>
      '${storeRequest(requestId)}/cancel';

  // --- Online payment (Moyasar; bearer only) ---
  /// A POST of `type`, `id` and `callback`; answers 201 with the
  /// `payment_url` to open. Asking twice answers the same link.
  static const String moyasarPayments = '$_v1/customer/payments/moyasar';

  /// The payment's real status — the server asks Moyasar itself.
  static String moyasarPayment(String paymentId) =>
      '$moyasarPayments/${Uri.encodeComponent(paymentId)}';

  // --- Support (public) ---
  /// `business_name`, `phone`, `whatsapp`, `email`, `address`,
  /// `working_hours`, `faqs` — no token needed.
  static const String supportInfo = '$_v1/customer/support-info';

  // --- Delivery subscriptions ---
  /// Takes the zone as the `zone_id` query parameter.
  static const String subscriptionPlans = '$_v1/customer/subscription-plans';
  static const String currentSubscription =
      '$_v1/customer/subscriptions/current';
  static const String subscriptionPurchaseIntent =
      '$_v1/customer/subscriptions/purchase-intent';
}
