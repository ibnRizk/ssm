import 'package:intl/intl.dart';

import '../../../../core/utils/localized_text_current.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/vertical_timeline.dart';
import '../../domain/entities/parcel.dart';

extension ParcelStatusLabel on ParcelStatus {
  /// The app's own wording, for when the server sent no `status_label`.
  String get label => switch (this) {
    ParcelStatus.processing => Strings.parcelsStatusProcessing,
    ParcelStatus.atWarehouse => Strings.parcelsStatusAtWarehouse,
    ParcelStatus.outForDelivery => Strings.parcelsStatusOutForDelivery,
    ParcelStatus.failedDelivery => Strings.parcelsStatusFailedDelivery,
    ParcelStatus.returnedToWarehouse => Strings.parcelsStatusReturned,
    ParcelStatus.delivered => Strings.parcelsStatusDelivered,
  };

  /// A failed attempt or a return — shown in the error colour.
  bool get isSetback =>
      this == ParcelStatus.failedDelivery ||
      this == ParcelStatus.returnedToWarehouse;
}

extension ParcelLabels on Parcel {
  /// "Cash on delivery: 45 SAR" or "Prepaid".
  String get paymentLabel => paymentType == ParcelPaymentType.cod
      ? Strings.parcelsPaymentCod(
          formatAmount(codAmount),
          currencySymbol(currency),
        )
      : Strings.parcelsPaymentPrepaid;

  /// The server's `status_label` in the UI language, else the app's own.
  String get statusText => statusLabel?.current ?? status.label;

  /// The server's `tracking_steps` when it sent them — they already place
  /// a failed delivery or a return where it happened — else the app's own
  /// warehouse → out for delivery → delivered timeline.
  List<TimelineStep> get timeline => trackingSteps.isNotEmpty
      ? <TimelineStep>[
          for (final ParcelTrackingStep step in trackingSteps)
            TimelineStep(
              title: step.label.current,
              subtitle: step.at == null
                  ? ''
                  : DateFormat.MMMd(
                      currentLanguageCode,
                    ).add_jm().format(step.at!),
              state: step.current
                  ? TimelineStepState.active
                  : step.done
                  ? TimelineStepState.completed
                  : TimelineStepState.pending,
              isAlert: step.isSetback,
            ),
        ]
      : _localTimeline;

  /// One explicit row per status, since the flow isn't linear: a failed
  /// attempt stays on the delivery step, a return goes back to the
  /// warehouse step.
  List<TimelineStep> get _localTimeline {
    const TimelineStepState done = TimelineStepState.completed;
    const TimelineStepState now = TimelineStepState.active;
    const TimelineStepState later = TimelineStepState.pending;
    final (
      TimelineStepState warehouse,
      TimelineStepState delivering,
      TimelineStepState delivered,
    ) = switch (status) {
      ParcelStatus.processing => (later, later, later),
      ParcelStatus.atWarehouse ||
      ParcelStatus.returnedToWarehouse => (now, later, later),
      ParcelStatus.outForDelivery ||
      ParcelStatus.failedDelivery => (done, now, later),
      ParcelStatus.delivered => (done, done, done),
    };

    return <TimelineStep>[
      TimelineStep(
        title: Strings.parcelsStepArrivedTitle,
        subtitle: status == ParcelStatus.returnedToWarehouse
            ? Strings.parcelsStepReturnedSubtitle
            : Strings.parcelsStepArrivedSubtitle,
        state: warehouse,
        isAlert: status == ParcelStatus.returnedToWarehouse,
      ),
      TimelineStep(
        title: status == ParcelStatus.failedDelivery
            ? Strings.parcelsStepFailedTitle
            : Strings.parcelsStepDeliveringTitle,
        subtitle: switch (status) {
          ParcelStatus.failedDelivery => Strings.parcelsStepFailedSubtitle,
          ParcelStatus.outForDelivery ||
          ParcelStatus.delivered => Strings.parcelsStepDeliveringOnTheWay,
          _ when hasDropoffLocation =>
            Strings.parcelsStepDeliveringLocationSent,
          _ => Strings.parcelsStepDeliveringSubtitle,
        },
        state: delivering,
        isAlert: status == ParcelStatus.failedDelivery,
      ),
      TimelineStep(
        title: Strings.parcelsStepDeliveredTitle,
        subtitle: status == ParcelStatus.delivered
            ? Strings.parcelsStepDeliveredDone
            : Strings.parcelsStepDeliveredSubtitle,
        state: delivered,
      ),
    ];
  }
}

/// "Updated just now / 5 min ago / 3 h ago / on 12 Sep 2026", relative to
/// [now].
String parcelUpdatedLabel(DateTime updatedAt, DateTime now, String locale) {
  final Duration age = now.difference(updatedAt);
  if (age.inMinutes < 1) return Strings.parcelsUpdatedJustNow;
  if (age.inMinutes < 60) {
    return Strings.parcelsUpdatedMinutesAgo(age.inMinutes);
  }
  if (age.inHours < 24) return Strings.parcelsUpdatedHoursAgo(age.inHours);
  return Strings.parcelsUpdatedOn(
    DateFormat.yMMMd(locale).format(updatedAt.toLocal()),
  );
}
