import 'package:flutter/material.dart';

import '../../../../core/media/picked_photo.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/localized_text_current.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/utils/values/strings.dart';
import '../../domain/entities/store_request.dart';
import '../../domain/entities/store_request_details.dart';
import '../cubit/store_request_form_state.dart';
import '../cubit/store_request_state.dart';

extension StoreRequestStatusLabels on StoreRequestStatus {
  String get label => switch (this) {
    StoreRequestStatus.pending => Strings.storeRequestStatusPending,
    StoreRequestStatus.quoted => Strings.storeRequestStatusQuoted,
    StoreRequestStatus.accepted => Strings.storeRequestStatusAccepted,
    StoreRequestStatus.rejected => Strings.storeRequestStatusRejected,
    StoreRequestStatus.declined => Strings.storeRequestStatusDeclined,
    StoreRequestStatus.cancelled => Strings.storeRequestStatusCancelled,
  };

  /// What happens next, under the status.
  String get description => switch (this) {
    StoreRequestStatus.pending => Strings.storeRequestPendingBody,
    StoreRequestStatus.quoted => Strings.storeRequestQuotedBody,
    StoreRequestStatus.accepted => Strings.storeRequestAcceptedBody,
    StoreRequestStatus.rejected => Strings.storeRequestRejectedBody,
    StoreRequestStatus.declined => Strings.storeRequestDeclinedBody,
    StoreRequestStatus.cancelled => Strings.storeRequestCancelledBody,
  };

  IconData get icon => switch (this) {
    StoreRequestStatus.pending => Icons.hourglass_top_rounded,
    StoreRequestStatus.quoted => Icons.request_quote_rounded,
    StoreRequestStatus.accepted => Icons.check_circle_rounded,
    StoreRequestStatus.rejected ||
    StoreRequestStatus.declined ||
    StoreRequestStatus.cancelled => Icons.cancel_rounded,
  };

  /// (background, foreground).
  (Color, Color) colors(AppColors c) => switch (this) {
    StoreRequestStatus.pending => (c.secondaryLight, c.secondary),
    StoreRequestStatus.quoted => (c.warningLight, c.warning),
    StoreRequestStatus.accepted => (c.successLight, c.success),
    StoreRequestStatus.rejected ||
    StoreRequestStatus.declined ||
    StoreRequestStatus.cancelled => (c.errorLight, c.error),
  };
}

extension StoreRequestDetailsLabels on StoreRequestDetails {
  /// The server's `status_label` in the UI language, else the app's own.
  String get statusText => statusLabel?.current ?? status.label;

  String money(double amount) =>
      '${formatAmount(amount)} ${currencySymbol(currency)}';
}

extension StoreRequestRefusalMessage on StoreRequestActionRefused {
  /// An expired / no-longer-actionable quote says so; another outdated
  /// answer says the request moved on; anything else is the failure's own.
  String get message => quoteUnavailable
      ? Strings.storeRequestQuoteUnavailable
      : outdated
      ? Strings.storeRequestOutdated
      : failure.userMessage;
}

extension StoreRequestFormNoticeMessage on StoreRequestFormNotice {
  String get message => switch (this) {
    StoreRequestIncomplete(:final issue) => switch (issue) {
      StoreRequestIssue.noDeliveryLocation =>
        Strings.storeRequestIssueNoLocation,
      StoreRequestIssue.noContent => Strings.storeRequestIssueNoContent,
    },
    StoreRequestPhotoRejected(:final issue) => switch (issue) {
      PhotoIssue.tooLarge => Strings.storeRequestPhotoTooLarge,
      PhotoIssue.unsupportedType => Strings.storeRequestPhotoUnsupported,
    },
    // 422s (outside the zone, not a request store) carry the backend's
    // localized message.
    StoreRequestActionFailed(:final failure) => failure.userMessage,
  };
}
