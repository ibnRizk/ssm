import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/vertical_timeline.dart';
import '../../domain/entities/order_status.dart';

extension OrderStatusLabels on OrderStatus {
  /// The banner's headline: the current step's title, or what went wrong.
  /// [courierPurchase]: a pharmacy order, which the courier buys himself.
  String headline({bool courierPurchase = false}) => switch (this) {
    OrderStatus.rejected => Strings.orderTrackingRejectedTitle,
    OrderStatus.cancelled => Strings.orderTrackingCancelledTitle,
    OrderStatus.assignmentFailed => Strings.orderTrackingAssignmentFailedTitle,
    OrderStatus.driverAccepted when courierPurchase =>
      Strings.pharmacyTrackingHeadingTitle,
    _
        when courierPurchase &&
            courierPurchaseStage == OrderStage.courierToStore =>
      Strings.pharmacyTrackingSearchingTitle,
    _ when courierPurchase => stage!.pharmacyTitle,
    _ => stage!.title,
  };

  String description({bool courierPurchase = false}) => switch (this) {
    OrderStatus.delivered => Strings.orderTrackingStepDeliveredSubtitle,
    OrderStatus.assignmentFailed =>
      courierPurchase
          ? Strings.pharmacyTrackingRetryDescription
          : Strings.orderTrackingAssignmentFailedDescription,
    _ when isFailed => Strings.orderTrackingFailedDescription,
    _ when courierPurchase => Strings.pharmacyTrackingDescription,
    _ => Strings.orderTrackingStatusDescription,
  };

  /// What the chat with the store is good for at this status.
  String get chatHint => isChatOpen
      ? Strings.orderChatEntryOpen
      : isFinal
      ? Strings.orderChatEntryClosed
      : Strings.orderChatEntryWaiting;

  /// The steps, marked against this status — a [courierPurchase] has no
  /// "preparing" one. A failed order shows only its first step as done —
  /// how far it got isn't known.
  List<TimelineStep> timeline(
    String storeName, {
    bool courierPurchase = false,
  }) {
    final OrderStage? current = courierPurchase ? courierPurchaseStage : stage;
    return <TimelineStep>[
      for (final OrderStage step in OrderStage.values)
        if (!courierPurchase || step != OrderStage.preparing)
          TimelineStep(
            title: courierPurchase ? step.pharmacyTitle : step.title,
            subtitle: courierPurchase
                ? step.pharmacySubtitle
                : step.subtitle(storeName),
            state: switch (current) {
              null =>
                step == OrderStage.placed
                    ? TimelineStepState.completed
                    : TimelineStepState.pending,
              // Delivered is the end: nothing left in progress.
              OrderStage.delivered => TimelineStepState.completed,
              _ when step.index < current.index => TimelineStepState.completed,
              _ when step == current => TimelineStepState.active,
              _ => TimelineStepState.pending,
            },
          ),
    ];
  }
}

extension on OrderStage {
  String get title => switch (this) {
    OrderStage.placed => Strings.orderTrackingStepSentTitle,
    OrderStage.preparing => Strings.orderTrackingStepPreparingTitle,
    OrderStage.courierToStore => Strings.orderTrackingStepCourierToStoreTitle,
    OrderStage.courierToCustomer => Strings.orderTrackingStepCourierToYouTitle,
    OrderStage.delivered => Strings.orderTrackingStepDeliveredTitle,
  };

  String get pharmacyTitle => switch (this) {
    OrderStage.placed => Strings.pharmacyTrackingSentTitle,
    OrderStage.courierToStore => Strings.pharmacyTrackingCourierTitle,
    _ => title,
  };

  String get pharmacySubtitle => switch (this) {
    OrderStage.placed => Strings.pharmacyTrackingSentSubtitle,
    OrderStage.preparing ||
    OrderStage.courierToStore => Strings.pharmacyTrackingCourierSubtitle,
    OrderStage.courierToCustomer => Strings.pharmacyTrackingToYouSubtitle,
    OrderStage.delivered => Strings.orderTrackingStepDeliveredSubtitle,
  };

  String subtitle(String storeName) => switch (this) {
    OrderStage.placed => Strings.orderTrackingStepSentSubtitle,
    OrderStage.preparing => Strings.orderTrackingStepPreparingSubtitle(
      storeName,
    ),
    OrderStage.courierToStore =>
      Strings.orderTrackingStepCourierToStoreSubtitle,
    OrderStage.courierToCustomer =>
      Strings.orderTrackingStepCourierToYouSubtitle,
    OrderStage.delivered => Strings.orderTrackingStepDeliveredSubtitle,
  };
}
