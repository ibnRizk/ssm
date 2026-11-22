import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/localized_text_current.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/utils/values/strings.dart';
import '../../domain/entities/pharmacy_request_details.dart';

extension PharmacyRequestStatusLabels on PharmacyRequestStatus {
  String get label => switch (this) {
    PharmacyRequestStatus.pending => Strings.pharmacyRequestStatusPending,
    PharmacyRequestStatus.quoted => Strings.pharmacyRequestStatusQuoted,
    PharmacyRequestStatus.accepted => Strings.pharmacyRequestStatusAccepted,
    PharmacyRequestStatus.rejected => Strings.pharmacyRequestStatusRejected,
    PharmacyRequestStatus.declined => Strings.pharmacyRequestStatusDeclined,
    PharmacyRequestStatus.cancelled => Strings.pharmacyRequestStatusCancelled,
  };

  /// What happens next, under the status.
  String get description => switch (this) {
    PharmacyRequestStatus.pending => Strings.pharmacyRequestPendingBody,
    PharmacyRequestStatus.quoted => Strings.pharmacyRequestQuotedBody,
    PharmacyRequestStatus.accepted => Strings.pharmacyRequestAcceptedBody,
    PharmacyRequestStatus.rejected => Strings.pharmacyRequestRejectedBody,
    PharmacyRequestStatus.declined => Strings.pharmacyRequestDeclinedBody,
    PharmacyRequestStatus.cancelled => Strings.pharmacyRequestCancelledBody,
  };

  IconData get icon => switch (this) {
    PharmacyRequestStatus.pending => Icons.hourglass_top_rounded,
    PharmacyRequestStatus.quoted => Icons.request_quote_rounded,
    PharmacyRequestStatus.accepted => Icons.check_circle_rounded,
    PharmacyRequestStatus.rejected ||
    PharmacyRequestStatus.declined ||
    PharmacyRequestStatus.cancelled => Icons.cancel_rounded,
  };

  /// (background, foreground).
  (Color, Color) colors(AppColors c) => switch (this) {
    PharmacyRequestStatus.pending => (c.secondaryLight, c.secondary),
    PharmacyRequestStatus.quoted => (c.warningLight, c.warning),
    PharmacyRequestStatus.accepted => (c.successLight, c.success),
    PharmacyRequestStatus.rejected ||
    PharmacyRequestStatus.declined ||
    PharmacyRequestStatus.cancelled => (c.errorLight, c.error),
  };
}

extension PharmacyRequestDetailsLabels on PharmacyRequestDetails {
  /// The server's `status_label` in the UI language, else the app's own.
  String get statusText => statusLabel?.current ?? status.label;

  String money(double amount) =>
      '${formatAmount(amount)} ${currencySymbol(currency)}';
}
