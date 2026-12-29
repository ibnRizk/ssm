import 'dart:typed_data';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/realtime/realtime_event.dart';
import 'package:ssm/features/pharmacy/domain/entities/pharmacy_request_details.dart';
import 'package:ssm/features/pharmacy/domain/repos/pharmacy_requests_repository.dart';
import 'package:ssm/features/pharmacy/presentation/cubit/pharmacy_request_cubit.dart';
import 'package:ssm/features/pharmacy/presentation/cubit/pharmacy_request_state.dart';

import '../../helpers/fake_realtime_repository.dart';

const PharmacyRequestDetails _request = PharmacyRequestDetails(
  id: 13,
  status: PharmacyRequestStatus.accepted,
  deliveryFee: 11.5,
  orderId: 100090,
);

/// Answers at once with what each test sets; records calls.
class _FakeRepository implements PharmacyRequestsRepository {
  List<Either<Failure, PharmacyRequestDetails>> details =
      <Either<Failure, PharmacyRequestDetails>>[
        const Right<Failure, PharmacyRequestDetails>(_request),
      ];
  Either<Failure, Uint8List> prescription = Right<Failure, Uint8List>(
    Uint8List.fromList(<int>[1, 2, 3]),
  );
  int getCalls = 0;
  int prescriptionCalls = 0;

  @override
  Future<Either<Failure, PharmacyRequestDetails>> getRequest(int id) async {
    final Either<Failure, PharmacyRequestDetails> next =
        details[getCalls < details.length ? getCalls : details.length - 1];
    getCalls++;
    return next;
  }

  @override
  Future<Either<Failure, Uint8List>> getPrescription(int id) async {
    prescriptionCalls++;
    return prescription;
  }
}

void main() {
  late _FakeRepository repository;
  late FakeRealtimeRepository realtime;
  late PharmacyRequestCubit cubit;

  setUp(() {
    repository = _FakeRepository();
    realtime = FakeRealtimeRepository();
    cubit = PharmacyRequestCubit(
      requestId: 13,
      repository: repository,
      realtime: realtime,
    );
  });

  tearDown(() => cubit.close());

  PharmacyRequestLoaded loaded() => cubit.state as PharmacyRequestLoaded;

  group('load', () {
    test('shows the request', () async {
      await cubit.load();

      expect(loaded().request, _request);
    });

    test('a first-load failure is a retryable error', () async {
      repository.details = <Either<Failure, PharmacyRequestDetails>>[
        const Left<Failure, PharmacyRequestDetails>(NotFoundFailure()),
      ];

      await cubit.load();

      expect(cubit.state, const PharmacyRequestError(NotFoundFailure()));
    });

    test('a failed refresh keeps the request and says so', () async {
      await cubit.load();
      repository.details = <Either<Failure, PharmacyRequestDetails>>[
        const Left<Failure, PharmacyRequestDetails>(NetworkFailure()),
      ];
      repository.getCalls = 0;

      await cubit.refresh();

      expect(loaded().request, _request);
      expect(loaded().notice, isA<RefreshFailed>());
    });
  });

  group('prescription', () {
    const PharmacyRequestDetails withImage = PharmacyRequestDetails(
      id: 13,
      status: PharmacyRequestStatus.pending,
      hasPrescription: true,
    );

    test('is fetched once the request says it has one', () async {
      repository.details = <Either<Failure, PharmacyRequestDetails>>[
        const Right<Failure, PharmacyRequestDetails>(withImage),
      ];

      await cubit.load();
      await pumpEventQueue();

      expect(repository.prescriptionCalls, 1);
      expect(loaded().prescription, isA<PrescriptionReady>());
    });

    test('is not fetched without one', () async {
      await cubit.load();
      await pumpEventQueue();

      expect(repository.prescriptionCalls, 0);
    });

    test('a failure can be retried', () async {
      repository
        ..details = <Either<Failure, PharmacyRequestDetails>>[
          const Right<Failure, PharmacyRequestDetails>(withImage),
        ]
        ..prescription = const Left<Failure, Uint8List>(NetworkFailure());

      await cubit.load();
      await pumpEventQueue();
      expect(loaded().prescription, isA<PrescriptionFailed>());

      repository.prescription = Right<Failure, Uint8List>(
        Uint8List.fromList(<int>[1]),
      );
      await cubit.loadPrescription();

      expect(loaded().prescription, isA<PrescriptionReady>());
    });
  });

  group('realtime', () {
    test('a notification about this request refetches it', () async {
      await cubit.load();

      realtime.emit(
        const NotificationCreated(
          type: 'ssm.pharmacy.request_quoted',
          entityType: 'pharmacy_request',
          entityId: '13',
        ),
      );
      await pumpEventQueue();

      expect(repository.getCalls, 2);
    });

    test('a pharmacy notification without an id refetches too', () async {
      await cubit.load();

      realtime.emit(
        const NotificationCreated(type: 'ssm.pharmacy.request_rejected'),
      );
      await pumpEventQueue();

      expect(repository.getCalls, 2);
    });

    test(
      "another request's or another kind's notification is ignored",
      () async {
        await cubit.load();

        realtime
          ..emit(
            const NotificationCreated(
              type: 'ssm.pharmacy.request_quoted',
              entityType: 'pharmacy_request',
              entityId: '99',
            ),
          )
          ..emit(const NotificationCreated(type: 'ssm.order.delivered'))
          ..emit(const OrderStatusChanged(13));
        await pumpEventQueue();

        expect(repository.getCalls, 1);
      },
    );

    test('a reconnect refetches', () async {
      await cubit.load();

      realtime.emit(const RealtimeReconnected());
      await pumpEventQueue();

      expect(repository.getCalls, 2);
    });
  });
}
