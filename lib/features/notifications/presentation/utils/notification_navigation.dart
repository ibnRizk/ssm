import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../core/push/notification_target.dart';

/// Opens what a notification is about — from a tapped push or an inbox row.
///
/// Detail screens are pushed, so Back returns to where the customer was;
/// tabs are switched to, which also closes the inbox if it's on top.
/// [fromInbox] stops a generic notification re-opening the inbox it was
/// tapped in.
void openNotificationTarget(
  BuildContext context,
  NotificationTarget target, {
  bool fromInbox = false,
}) {
  final GoRouter router = GoRouter.of(context);
  switch (target) {
    case OrderTarget(:final int orderId):
      router.push(AppRoutes.orderTrackingPath(orderId));
    case OrderChatTarget(:final int orderId):
      final String chat = AppRoutes.orderChatPath(orderId);
      // Already reading it: a second copy on top would only confuse Back.
      if (router.state.uri.path != chat) router.push(chat);
    case C2cParcelTarget(:final int parcelId):
      router.push(AppRoutes.c2cParcelPath(parcelId));
    // The details live inside the Parcels tab (its cubit is provided
    // there), so this switches to the tab with the details on top.
    case ParcelTarget(:final int parcelId):
      router.go(AppRoutes.parcelDetailPath(parcelId));
    case ParcelsTarget():
      router.go(AppRoutes.parcels);
    case PharmacyRequestTarget(:final int requestId):
      router.push(AppRoutes.pharmacyRequestPath(requestId));
    case StoreRequestTarget(:final int requestId):
      router.push(AppRoutes.storeRequestPath(requestId));
    case SubscriptionsTarget():
      router.go(AppRoutes.subscriptions);
    case InboxTarget():
      if (!fromInbox) router.push(AppRoutes.notifications);
  }
}

/// The icon a notification row shows for its target.
IconData notificationTargetIcon(NotificationTarget target) => switch (target) {
  OrderTarget() => Icons.receipt_long_rounded,
  OrderChatTarget() => Icons.chat_rounded,
  ParcelTarget() ||
  ParcelsTarget() ||
  C2cParcelTarget() => Icons.inventory_2_rounded,
  PharmacyRequestTarget() => Icons.medication_rounded,
  StoreRequestTarget() => Icons.shopping_basket_rounded,
  SubscriptionsTarget() => Icons.star_rounded,
  InboxTarget() => Icons.notifications_rounded,
};
