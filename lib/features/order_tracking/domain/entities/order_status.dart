/// The canonical order status (`ssm_status`) the merchant and driver drive,
/// in the order it normally advances. [rejected] and [cancelled] are
/// terminal alternatives; [assignmentFailed] is a pause the store recovers
/// from by retrying dispatch.
enum OrderStatus {
  pendingMerchant,
  accepted,
  preparing,
  readyForPickup,
  dispatching,
  driverAssigned,
  driverAccepted,
  pickedUp,
  outForDelivery,
  delivered,
  rejected,
  cancelled,
  assignmentFailed;

  /// The status to show. [canonical] (`ssm_status`) wins once the order is
  /// past pending. Until then it's null or [pendingMerchant], and a
  /// customer cancellation shows only in the legacy `order_status` — the
  /// backend records no canonical entry for it. Anything else reads as
  /// pending.
  static OrderStatus resolve(OrderStatus? canonical, String? legacyStatus) {
    if (canonical != null && canonical != pendingMerchant) return canonical;
    return switch (legacyStatus?.toLowerCase()) {
      'canceled' || 'cancelled' || 'failed' => cancelled,
      'delivered' => delivered,
      _ => pendingMerchant,
    };
  }

  /// The customer may still cancel: the merchant hasn't accepted yet, or no
  /// courier could be assigned (the backend's state machine allows both).
  /// A merchant accepting at the same moment makes the server refuse with
  /// 403, which the screen reports.
  bool get canBeCancelled =>
      this == pendingMerchant || this == assignmentFailed;

  /// Where this status sits on the customer's timeline. Null for the
  /// terminal failures, which leave the timeline.
  OrderStage? get stage => switch (this) {
    pendingMerchant => OrderStage.placed,
    accepted || preparing || readyForPickup => OrderStage.preparing,
    // No courier accepted yet: the store can retry dispatch, so the order
    // is still waiting for one, not over.
    dispatching ||
    driverAssigned ||
    driverAccepted ||
    assignmentFailed => OrderStage.courierToStore,
    pickedUp || outForDelivery => OrderStage.courierToCustomer,
    delivered => OrderStage.delivered,
    rejected || cancelled => null,
  };

  /// Same, for an order the courier buys himself (a pharmacy request): no
  /// store prepares it, so it goes from placed straight to the courier.
  OrderStage? get courierPurchaseStage =>
      stage == OrderStage.preparing ? OrderStage.courierToStore : stage;

  bool get isFailed => stage == null;

  /// Ready, but no courier has taken it yet — dispatch is searching, or
  /// searching again after nobody accepted. The screen shows it's working.
  bool get isLookingForCourier =>
      this == dispatching || this == assignmentFailed;

  /// Nothing changes after these — polling stops.
  bool get isFinal => this == delivered || isFailed;

  /// The store has taken the order and it isn't over: the customer and the
  /// store may message each other.
  bool get isChatOpen => this != pendingMerchant && !isFinal;

  /// The courier is on the way and completes the delivery with the
  /// customer's delivery OTP.
  bool get needsDeliveryOtp => this == outForDelivery;
}

/// The customer-facing steps of an order, in order.
enum OrderStage {
  placed,
  preparing,
  courierToStore,
  courierToCustomer,
  delivered,
}
