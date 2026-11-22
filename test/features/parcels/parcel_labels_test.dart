import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/utils/localized_text.dart';
import 'package:ssm/core/widgets/vertical_timeline.dart';
import 'package:ssm/features/parcels/domain/entities/parcel.dart';
import 'package:ssm/features/parcels/presentation/utils/parcel_labels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/test_strings.dart';

Parcel _parcel(ParcelStatus status, {GeoPoint? dropoff}) => Parcel(
  id: 1,
  reference: 'SSM-P1',
  status: status,
  paymentType: ParcelPaymentType.prepaid,
  codAmount: 0,
  deliveryFee: 0,
  currency: 'SAR',
  dropoffLocation: dropoff,
);

const GeoPoint _point = GeoPoint(latitude: 24.7, longitude: 46.7);

List<TimelineStepState> _states(Parcel parcel) =>
    parcel.timeline.map((TimelineStep s) => s.state).toList();

void main() {
  setUpAll(() async {
    installEnglishStrings();
    await initializeDateFormatting('en');
  });

  tearDownAll(removeTestStrings);

  group('ParcelStatus', () {
    test('covers the documented warehouse statuses', () {
      expect(ParcelStatus.values, <ParcelStatus>[
        ParcelStatus.processing,
        ParcelStatus.atWarehouse,
        ParcelStatus.outForDelivery,
        ParcelStatus.failedDelivery,
        ParcelStatus.returnedToWarehouse,
        ParcelStatus.delivered,
      ]);
    });

    test('a failed delivery and a return are setbacks', () {
      expect(
        ParcelStatus.values.where((ParcelStatus s) => s.isSetback),
        <ParcelStatus>[
          ParcelStatus.failedDelivery,
          ParcelStatus.returnedToWarehouse,
        ],
      );
    });
  });

  group('status text', () {
    test("prefers the server's label, in the UI language", () {
      const Parcel parcel = Parcel(
        id: 1,
        reference: '1',
        status: ParcelStatus.outForDelivery,
        paymentType: ParcelPaymentType.prepaid,
        codAmount: 0,
        deliveryFee: 0,
        currency: 'SAR',
        statusLabel: LocalizedText.translated(<String, String>{
          'ar': 'قيد التوصيل',
          'en': 'On its way',
        }),
      );
      expect(parcel.statusText, 'On its way');
    });

    test("falls back to the app's own label", () {
      expect(
        _parcel(ParcelStatus.failedDelivery).statusText,
        'Delivery failed',
      );
    });
  });

  group('server tracking_steps', () {
    Parcel withSteps(List<ParcelTrackingStep> steps) => Parcel(
      id: 1,
      reference: '1',
      status: ParcelStatus.failedDelivery,
      paymentType: ParcelPaymentType.prepaid,
      codAmount: 0,
      deliveryFee: 0,
      currency: 'SAR',
      trackingSteps: steps,
    );

    test('drive the timeline: done, current, pending, and setbacks', () {
      final List<TimelineStep> steps = withSteps(<ParcelTrackingStep>[
        const ParcelTrackingStep(
          status: 'ARRIVED_AT_WAREHOUSE',
          label: LocalizedText.plain('Arrived'),
          done: true,
          current: false,
        ),
        const ParcelTrackingStep(
          status: 'FAILED_DELIVERY',
          label: LocalizedText.plain('Delivery failed'),
          done: true,
          current: true,
        ),
        const ParcelTrackingStep(
          status: 'DELIVERED',
          label: LocalizedText.plain('Delivered'),
          done: false,
          current: false,
        ),
      ]).timeline;

      expect(steps.map((TimelineStep s) => s.title), <String>[
        'Arrived',
        'Delivery failed',
        'Delivered',
      ]);
      expect(steps.map((TimelineStep s) => s.state), <TimelineStepState>[
        TimelineStepState.completed,
        TimelineStepState.active,
        TimelineStepState.pending,
      ]);
      expect(steps.map((TimelineStep s) => s.isAlert), <bool>[
        false,
        true,
        false,
      ]);
    });

    test('a step reached shows when; one not reached has no subtitle', () {
      final List<TimelineStep> steps = withSteps(<ParcelTrackingStep>[
        ParcelTrackingStep(
          label: const LocalizedText.plain('Arrived'),
          done: true,
          current: false,
          at: DateTime(2026, 11, 16, 18, 5),
        ),
        const ParcelTrackingStep(
          label: LocalizedText.plain('Delivered'),
          done: false,
          current: false,
        ),
      ]).timeline;

      // intl may join date and time with a non-breaking space.
      expect(steps[0].subtitle, allOf(contains('Nov 16'), contains('6:05')));
      expect(steps[1].subtitle, isEmpty);
    });
  });

  group('timeline step states', () {
    test('processing: nothing reached yet', () {
      expect(_states(_parcel(ParcelStatus.processing)), <TimelineStepState>[
        TimelineStepState.pending,
        TimelineStepState.pending,
        TimelineStepState.pending,
      ]);
    });

    test('at the warehouse: the first step is current', () {
      expect(_states(_parcel(ParcelStatus.atWarehouse)), <TimelineStepState>[
        TimelineStepState.active,
        TimelineStepState.pending,
        TimelineStepState.pending,
      ]);
    });

    test('out for delivery: warehouse done, delivery current', () {
      expect(_states(_parcel(ParcelStatus.outForDelivery)), <TimelineStepState>[
        TimelineStepState.completed,
        TimelineStepState.active,
        TimelineStepState.pending,
      ]);
    });

    test('delivered: every step done', () {
      expect(_states(_parcel(ParcelStatus.delivered)), <TimelineStepState>[
        TimelineStepState.completed,
        TimelineStepState.completed,
        TimelineStepState.completed,
      ]);
    });

    test('failed delivery: stays on the delivery step, as an alert', () {
      final List<TimelineStep> steps = _parcel(
        ParcelStatus.failedDelivery,
      ).timeline;

      expect(steps.map((TimelineStep s) => s.state), <TimelineStepState>[
        TimelineStepState.completed,
        TimelineStepState.active,
        TimelineStepState.pending,
      ]);
      expect(steps[1].isAlert, isTrue);
      expect(steps[1].title, 'Delivery attempt failed');
      // Never shown as delivered.
      expect(steps[2].state, TimelineStepState.pending);
    });

    test('returned to the warehouse: back on the first step, as an alert', () {
      final List<TimelineStep> steps = _parcel(
        ParcelStatus.returnedToWarehouse,
      ).timeline;

      expect(steps.map((TimelineStep s) => s.state), <TimelineStepState>[
        TimelineStepState.active,
        TimelineStepState.pending,
        TimelineStepState.pending,
      ]);
      expect(steps[0].isAlert, isTrue);
      expect(
        steps[0].subtitle,
        'Returned to the warehouse — it will be sent out again',
      );
    });
  });

  group('timeline subtitles', () {
    String deliveringSubtitle(Parcel parcel) => parcel.timeline[1].subtitle;

    test('asks for the location while none was sent', () {
      expect(
        deliveringSubtitle(_parcel(ParcelStatus.atWarehouse)),
        'Waiting for you to send your location',
      );
    });

    test('confirms a location that was sent', () {
      expect(
        deliveringSubtitle(_parcel(ParcelStatus.atWarehouse, dropoff: _point)),
        'Location received — delivery starts soon',
      );
    });

    test('says the driver is on the way once out for delivery', () {
      expect(
        deliveringSubtitle(_parcel(ParcelStatus.outForDelivery)),
        'The driver is on the way to you',
      );
    });

    test('the last step confirms delivery', () {
      expect(
        _parcel(ParcelStatus.delivered).timeline[2].subtitle,
        'Delivered to you',
      );
    });
  });

  group('parcelUpdatedLabel', () {
    final DateTime now = DateTime(2026, 9, 26, 10);

    String label(DateTime updatedAt) =>
        parcelUpdatedLabel(updatedAt, now, 'en');

    test('under a minute is "just now"', () {
      expect(
        label(now.subtract(const Duration(seconds: 30))),
        'Updated just now',
      );
    });

    test('a timestamp in the future (clock skew) is "just now"', () {
      expect(label(now.add(const Duration(minutes: 3))), 'Updated just now');
    });

    test('minutes', () {
      expect(
        label(now.subtract(const Duration(minutes: 5))),
        'Updated 5 min ago',
      );
    });

    test('hours', () {
      expect(label(now.subtract(const Duration(hours: 3))), 'Updated 3 h ago');
    });

    test('a day or more shows the date', () {
      expect(label(DateTime(2026, 9, 24, 10)), 'Updated Sep 24, 2026');
    });
  });
}
