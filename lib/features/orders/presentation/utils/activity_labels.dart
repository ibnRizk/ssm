import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/localized_text_current.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/utils/values/strings.dart';
import '../../domain/entities/activity_item.dart';
import '../../domain/entities/order_list_entry.dart';
import 'order_list_labels.dart';

/// How a card's status pill reads at a glance.
enum ActivityTone { active, done, problem }

extension ActivityKindLabels on ActivityKind {
  /// The small type badge, and the title when the server sent none.
  String get label => switch (this) {
    ActivityKind.order => Strings.ordersKindStore,
    ActivityKind.pharmacyRequest => Strings.ordersKindPharmacy,
    ActivityKind.storeRequest => Strings.ordersKindStoreRequest,
    ActivityKind.parcel => Strings.ordersKindParcel,
    ActivityKind.c2cParcel => Strings.ordersKindC2cParcel,
  };
}

extension ActivityItemLabels on ActivityItem {
  String get titleText => title ?? order?.storeName ?? kind.label;

  /// The server's ready label; for a store order without one, the app's
  /// own. Empty when nothing is known — the pill is then left out. An order
  /// still to be paid online says so, whatever the server calls it.
  String get statusText => order?.awaitsPayment ?? false
      ? Strings.paymentAwaitingTitle
      : statusLabel?.current ?? order?.status.label ?? '';

  ActivityTone get tone {
    final String raw = status?.toLowerCase() ?? '';
    if (RegExp(
      'cancel|reject|fail|declin|expire|refund|return',
    ).hasMatch(raw)) {
      return ActivityTone.problem;
    }
    if (raw.isEmpty && order != null) {
      return switch (order!.status) {
        OrderListStatus.delivered => ActivityTone.done,
        OrderListStatus.cancelled ||
        OrderListStatus.refunded => ActivityTone.problem,
        _ => ActivityTone.active,
      };
    }
    return isCurrent ? ActivityTone.active : ActivityTone.done;
  }

  /// The status pill: (background, text).
  (Color, Color) toneColors(AppColors c) => switch (tone) {
    ActivityTone.active => (c.secondaryLight, c.secondaryDark),
    ActivityTone.done => (c.successLight, c.success),
    ActivityTone.problem => (c.errorLight, c.error),
  };

  IconData get icon => switch (kind) {
    ActivityKind.order => order?.icon ?? Icons.storefront_rounded,
    ActivityKind.pharmacyRequest => Icons.medication_rounded,
    ActivityKind.storeRequest => Icons.shopping_basket_rounded,
    ActivityKind.parcel => Icons.inventory_2_rounded,
    ActivityKind.c2cParcel => Icons.local_shipping_rounded,
  };

  /// The icon tile: (background, icon).
  (Color, Color) iconColors(AppColors c) => switch (kind) {
    ActivityKind.order => order?.iconColors(c) ?? (c.primaryLight, c.primary),
    ActivityKind.pharmacyRequest => (c.successLight, c.success),
    ActivityKind.storeRequest => (c.warningLight, c.warning),
    ActivityKind.parcel => (c.secondaryLight, c.secondary),
    ActivityKind.c2cParcel => (c.info.withValues(alpha: 0.12), c.info),
  };

  /// "Today, 8:24 PM · #100089" — each part only when known.
  String metaLine(DateTime now, String locale) {
    final DateTime? at = createdAt;
    final String? ref = reference ?? (id == null ? null : '$id');
    return <String>[
      if (at != null) orderDateLabel(at, now, locale),
      if (ref != null) '#$ref',
    ].join(' · ');
  }

  /// "Burger ×2 + Fries" for a store order with its products, else
  /// "3 items"; null when nothing is known.
  String? get itemsText {
    final String fromOrder = order?.itemsLabel ?? '';
    if (fromOrder.isNotEmpty) return fromOrder;
    final int? count = itemsCount;
    return count == null || count <= 0 ? null : Strings.ordersItemsCount(count);
  }

  String? get amountText {
    final double? value = amount;
    return value == null
        ? null
        : '${formatAmount(value)} ${currencySymbol(currency)}';
  }
}
