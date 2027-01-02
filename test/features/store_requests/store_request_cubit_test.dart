import 'dart:async';
import 'dart:typed_data';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/media/picked_photo.dart';
import 'package:ssm/core/push/push_payload.dart';
import 'package:ssm/core/realtime/realtime_event.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request_details.dart';
import 'package:ssm/features/store_requests/domain/repos/store_requests_repository.dart';
import 'package:ssm/features/store_requests/presentation/cubit/store_request_cubit.dart';
import 'package:ssm/features/store_requests/presentation/cubit/store_request_state.dart';

import '../../helpers/fake_push_repository.dart';
import '../../helpers/fake_realtime_repository.dart';

// ---------------------------------------------------------------------------
// Fixtures
// ---------------------------------------------------------------------------

const StoreRequestDetails _pending = StoreRequestDetails(
  id: 51,
  status: StoreRequestStatus.pending,
);

const StoreRequestDetails _quoted = StoreRequestDetails(
  id: 51,
  status: StoreRequestStatus.quoted,
  itemsAmount: 18.5,
  deliveryFee: 11.5,
  totalAmount: 30.0,
);

const StoreRequestDetails _accepted = StoreRequestDetails(
  id: 51,
  status: StoreRequestStatus.accepted,
  orderId: 100,
);

const StoreRequestDetails _quotedWithImage = StoreRequestDetails(
  id: 51,
  status: StoreRequestStatus.quoted,
  imagesCount: 2,
);

// ---------------------------------------------------------------------------
// Hand-written fake
// ---------------------------------------------------------------------------

class _FakeRepository implements StoreRequestsRepository {
  List<Either<Failure, StoreRequestDetails>> details =
      <Either<Failure, StoreRequestDetails>>[
        const Right<Failure, StoreRequestDetails>(_quoted),
      ];

  Either<Failure, Uint8List> imageAnswer = Right<Failure, Uint8List>(
    Uint8List.fromList(<int>[1, 2, 3]),
  );

  Either<Failure, StoreQuoteAcceptance> acceptAnswer =
      const Right<Failure, StoreQuoteAcceptance>(
        StoreQuoteAcceptance(orderId: 100, total: 30.0),
      );

  Either<Failure, Unit> rejectAnswer = const Right<Failure, Unit>(unit);

  Either<Failure, Unit> cancelAnswer = const Right<Failure, Unit>(unit);

  Completer<void>? actionGate;

  int getCalls = 0;
  int imageCalls = 0;
  int acceptCalls = 0;
  int rejectCalls = 0;
  int cancelCalls = 0;
  final List<String> acceptKeysPassed = <String>[];

  @override
  Future<Either<Failure, StoreRequestDetails>> getRequest(int requestId) async {
    final Either<Failure, StoreRequestDetails> next =
        details[getCalls < details.length ? getCalls : details.length - 1];
    getCalls++;
    return next;
  }

  final List<int> imageIndexesAsked = <int>[];

  @override
  Future<Either<Failure, Uint8List>> getImage(int requestId, int index) async {
    imageCalls++;
    imageIndexesAsked.add(index);
    return imageAnswer;
  }

  @override
  Future<Either<Failure, StoreQuoteAcceptance>> acceptQuote(
    int requestId, {
    required String idempotencyKey,
  }) async {
    acceptCalls++;
    acceptKeysPassed.add(idempotencyKey);
    await actionGate?.future;
    return acceptAnswer;
  }

  final List<String?> rejectReasons = <String?>[];

  @override
  Future<Either<Failure, Unit>> rejectQuote(
    int requestId, {
    String? reason,
  }) async {
    rejectCalls++;
    rejectReasons.add(reason);
    await actionGate?.future;
    return rejectAnswer;
  }

  @override
  Future<Either<Failure, StoreRequestsPage>> getRequests({
    required int page,
    int limit = StoreRequestsRepository.pageSize,
  }) => throw UnimplementedError();

  @override
  Future<Either<Failure, Unit>> cancel(int requestId) async {
    cancelCalls++;
    await actionGate?.future;
    return cancelAnswer;
  }

  @override
  Future<Either<Failure, StoreRequestReceipt>> submit(
    StoreRequestDraft draft, {
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<Either<Failure, List<PickedPhoto>>> pickPhotos(
    PhotoSource source, {
    required int limit,
  }) => throw UnimplementedError();
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

StoreRequestLoaded _loaded(StoreRequestCubit cubit) =>
    cubit.state as StoreRequestLoaded;

void main() {
  late _FakeRepository repository;
  late FakeRealtimeRepository realtime;
  late StoreRequestCubit cubit;

  setUp(() {
    repository = _FakeRepository();
    realtime = FakeRealtimeRepository();
    cubit = StoreRequestCubit(
      requestId: 51,
      repository: repository,
      realtime: realtime,
    );
  });

  tearDown(() => cubit.close());

  group('paying online', () {
    test('a paid quote opens the order it became', () async {
      await cubit.load();
      final Future<void> accepted = expectLater(
        cubit.stream,
        emitsThrough(
          isA<StoreRequestLoaded>().having(
            (StoreRequestLoaded s) => s.notice,
            'notice',
            isA<StoreQuoteAccepted>().having(
              (StoreQuoteAccepted n) => n.orderId,
              'orderId',
              100,
            ),
          ),
        ),
      );

      await cubit.onPaymentEnded(unconfirmed: false, orderId: 100);

      await accepted;
    });

    test('it is never accepted by the app', () async {
      await cubit.load();

      await cubit.onPaymentEnded(unconfirmed: false, orderId: 100);

      expect(repository.acceptCalls, 0);
    });

    test('the request is re-read, whatever the answer', () async {
      await cubit.load();

      await cubit.onPaymentEnded(unconfirmed: true);

      expect(repository.getCalls, 2);
    });

    test('unconfirmed, the quote cannot also be accepted for cash', () async {
      await cubit.load();
      await cubit.onPaymentEnded(unconfirmed: true);

      await cubit.acceptQuote();
      await cubit.rejectQuote();

      expect(repository.acceptCalls + repository.rejectCalls, 0);
    });

    test('known to be unpaid, it can be', () async {
      await cubit.load();
      await cubit.onPaymentEnded(unconfirmed: true);
      await cubit.onPaymentEnded(unconfirmed: false);

      await cubit.acceptQuote();

      expect(repository.acceptCalls, 1);
    });
  });

  // -------------------------------------------------------------------------
  // load
  // -------------------------------------------------------------------------

  group('load', () {
    test('emits StoreRequestLoaded with the fetched request', () async {
      await cubit.load();

      expect(cubit.state, isA<StoreRequestLoaded>());
      expect(_loaded(cubit).request, _quoted);
    });

    test('a first-load failure emits StoreRequestError', () async {
      repository.details = <Either<Failure, StoreRequestDetails>>[
        const Left<Failure, StoreRequestDetails>(NotFoundFailure()),
      ];

      await cubit.load();

      expect(cubit.state, const StoreRequestError(NotFoundFailure()));
    });
  });

  // -------------------------------------------------------------------------
  // refresh
  // -------------------------------------------------------------------------

  group('refresh', () {
    test(
      'a refresh failure keeps the loaded request and adds RefreshFailed',
      () async {
        await cubit.load();
        repository.details = <Either<Failure, StoreRequestDetails>>[
          const Left<Failure, StoreRequestDetails>(NetworkFailure()),
        ];
        repository.getCalls = 0;

        await cubit.refresh();

        expect(cubit.state, isA<StoreRequestLoaded>());
        expect(_loaded(cubit).request, _quoted);
        expect(_loaded(cubit).notice, isA<StoreRequestRefreshFailed>());
      },
    );

    test(
      'concurrent refresh attempts are coalesced (fetching guard)',
      () async {
        await cubit.load();

        await Future.wait(<Future<void>>[cubit.refresh(), cubit.refresh()]);

        // Even though refresh was called twice, the guard prevents a second
        // in-flight fetch; at most 2 total calls (initial load + 1 refresh).
        expect(repository.getCalls, lessThanOrEqualTo(2));
      },
    );
  });

  // -------------------------------------------------------------------------
  // photos auto-load
  // -------------------------------------------------------------------------

  group('photos auto-load', () {
    test('photos are fetched automatically when imagesCount > 0', () async {
      repository.details = <Either<Failure, StoreRequestDetails>>[
        const Right<Failure, StoreRequestDetails>(_quotedWithImage),
      ];

      await cubit.load();
      await pumpEventQueue();

      expect(_loaded(cubit).photos, isA<StoreRequestPhotosReady>());
      expect(
        (_loaded(cubit).photos as StoreRequestPhotosReady).images,
        hasLength(_quotedWithImage.imagesCount),
      );
    });

    test('all images failing produces StoreRequestPhotosFailed', () async {
      repository.details = <Either<Failure, StoreRequestDetails>>[
        const Right<Failure, StoreRequestDetails>(_quotedWithImage),
      ];
      repository.imageAnswer = const Left<Failure, Uint8List>(NetworkFailure());

      await cubit.load();
      await pumpEventQueue();

      expect(_loaded(cubit).photos, isA<StoreRequestPhotosFailed>());
    });

    test("fetches photos by the server's indexes, not 0 … n−1", () async {
      repository.details = <Either<Failure, StoreRequestDetails>>[
        const Right<Failure, StoreRequestDetails>(
          StoreRequestDetails(
            id: 7,
            status: StoreRequestStatus.pending,
            imagesCount: 1,
            imageIndexes: <int>[1],
          ),
        ),
      ];

      await cubit.load();
      await pumpEventQueue();

      expect(repository.imageIndexesAsked, <int>[1]);
      expect(_loaded(cubit).photos, isA<StoreRequestPhotosReady>());
    });

    test('without server indexes, fetches 0 … imagesCount−1', () async {
      repository.details = <Either<Failure, StoreRequestDetails>>[
        const Right<Failure, StoreRequestDetails>(_quotedWithImage),
      ];

      await cubit.load();
      await pumpEventQueue();

      expect(repository.imageIndexesAsked, <int>[0, 1]);
    });

    test('no photo fetch when imagesCount is 0', () async {
      await cubit.load(); // _quoted has imagesCount = 0

      await pumpEventQueue();

      expect(repository.imageCalls, 0);
      expect(_loaded(cubit).photos, isA<StoreRequestPhotosNotLoaded>());
    });
  });

  // -------------------------------------------------------------------------
  // acceptQuote
  // -------------------------------------------------------------------------

  group('acceptQuote', () {
    setUp(() {
      // Ensure second fetch (after action) refreshes with _accepted.
      repository.details = <Either<Failure, StoreRequestDetails>>[
        const Right<Failure, StoreRequestDetails>(_quoted),
        const Right<Failure, StoreRequestDetails>(_accepted),
      ];
    });

    test('emits StoreQuoteAccepted then refetches', () async {
      await cubit.load();
      final List<StoreRequestNotice> notices = <StoreRequestNotice>[];
      final StreamSubscription<StoreRequestState> sub = cubit.stream.listen((
        StoreRequestState s,
      ) {
        if (s is StoreRequestLoaded && s.notice != null) {
          notices.add(s.notice!);
        }
      });
      addTearDown(sub.cancel);

      await cubit.acceptQuote();

      expect(repository.acceptCalls, 1);
      expect(notices, hasLength(greaterThanOrEqualTo(1)));
      expect(notices.first, isA<StoreQuoteAccepted>());
      expect((notices.first as StoreQuoteAccepted).orderId, 100);
      expect(repository.getCalls, 2, reason: 'refetched after accept');
    });

    test(
      'accept is not offered when request does not await customer',
      () async {
        repository.details = <Either<Failure, StoreRequestDetails>>[
          const Right<Failure, StoreRequestDetails>(_pending),
        ];
        await cubit.load();

        await cubit.acceptQuote();

        expect(repository.acceptCalls, 0);
      },
    );

    test('idempotency key is reused after NetworkFailure', () async {
      // The outcome is unknown and the refetch still shows it quoted (the
      // group's fixture would answer "accepted" here instead).
      repository.details = <Either<Failure, StoreRequestDetails>>[
        const Right<Failure, StoreRequestDetails>(_quoted),
      ];
      int keyCount = 0;
      await cubit.close();
      cubit = StoreRequestCubit(
        requestId: 51,
        repository: repository,
        realtime: realtime,
        newIdempotencyKey: () => 'key-${++keyCount}',
      );
      repository.acceptAnswer = const Left<Failure, StoreQuoteAcceptance>(
        NetworkFailure(),
      );
      await cubit.load();

      await cubit.acceptQuote(); // key-1, NetworkFailure → key kept

      // The state is loaded again (quoted) after the refresh.
      expect(_loaded(cubit).request.awaitsCustomer, isTrue);

      await cubit.acceptQuote(); // same key-1

      expect(keyCount, 1, reason: 'newIdempotencyKey not called a second time');
      expect(repository.acceptKeysPassed, <String>['key-1', 'key-1']);
    });

    test(
      'busy guard: a second action while one is in flight is ignored',
      () async {
        await cubit.load();
        repository.actionGate = Completer<void>();

        unawaited(cubit.acceptQuote());
        expect(_loaded(cubit).action, StoreRequestAction.accepting);

        await cubit.acceptQuote(); // ignored
        await cubit.rejectQuote(); // ignored

        expect(repository.acceptCalls, 1);
        expect(repository.rejectCalls, 0);

        repository.actionGate!.complete();
      },
    );

    test(
      '422 quoteNotActionable produces StoreRequestActionRefused(outdated: true)',
      () async {
        repository.acceptAnswer = const Left<Failure, StoreQuoteAcceptance>(
          ServerFailure(code: StoreRequestErrorCode.quoteNotActionable),
        );
        await cubit.load();
        final List<StoreRequestNotice> notices = <StoreRequestNotice>[];
        final StreamSubscription<StoreRequestState> sub = cubit.stream.listen((
          StoreRequestState s,
        ) {
          if (s is StoreRequestLoaded && s.notice != null) {
            notices.add(s.notice!);
          }
        });
        addTearDown(sub.cancel);

        await cubit.acceptQuote();

        expect(notices, isNotEmpty);
        final StoreRequestActionRefused refused =
            notices.first as StoreRequestActionRefused;
        expect(refused.outdated, isTrue);
        expect(refused.quoteUnavailable, isTrue);
      },
    );

    test('422 quoteNotActionable refetches the request', () async {
      repository.acceptAnswer = const Left<Failure, StoreQuoteAcceptance>(
        ServerFailure(code: StoreRequestErrorCode.quoteNotActionable),
      );
      repository.details = <Either<Failure, StoreRequestDetails>>[
        const Right<Failure, StoreRequestDetails>(_quoted),
        const Right<Failure, StoreRequestDetails>(
          StoreRequestDetails(id: 51, status: StoreRequestStatus.cancelled),
        ),
      ];
      await cubit.load();

      await cubit.acceptQuote();

      expect(repository.getCalls, 2);
      expect(_loaded(cubit).request.status, StoreRequestStatus.cancelled);
      expect(_loaded(cubit).request.awaitsCustomer, isFalse);
    });

    test('a plain failure is refused but not outdated', () async {
      repository.acceptAnswer = const Left<Failure, StoreQuoteAcceptance>(
        ServerFailure(code: 'something_else'),
      );
      await cubit.load();
      StoreRequestActionRefused? refused;
      final StreamSubscription<StoreRequestState> sub = cubit.stream.listen((
        StoreRequestState s,
      ) {
        if (s is StoreRequestLoaded && s.notice is StoreRequestActionRefused) {
          refused ??= s.notice! as StoreRequestActionRefused;
        }
      });
      addTearDown(sub.cancel);

      await cubit.acceptQuote();

      expect(refused?.outdated, isFalse);
      expect(refused?.quoteUnavailable, isFalse);
    });
  });

  // -------------------------------------------------------------------------
  // rejectQuote
  // -------------------------------------------------------------------------

  group('rejectQuote', () {
    test('emits StoreQuoteRejected then refetches', () async {
      await cubit.load();
      final List<StoreRequestNotice> notices = <StoreRequestNotice>[];
      final StreamSubscription<StoreRequestState> sub = cubit.stream.listen((
        StoreRequestState s,
      ) {
        if (s is StoreRequestLoaded && s.notice != null) {
          notices.add(s.notice!);
        }
      });
      addTearDown(sub.cancel);

      await cubit.rejectQuote();

      expect(repository.rejectCalls, 1);
      expect(notices.first, isA<StoreQuoteRejected>());
      expect(repository.getCalls, 2);
    });

    test('sends the trimmed reason', () async {
      await cubit.load();

      await cubit.rejectQuote(reason: '  Too expensive ');

      expect(repository.rejectReasons, <String?>['Too expensive']);
    });

    test('a blank reason is sent as none', () async {
      await cubit.load();

      await cubit.rejectQuote(reason: '   ');

      expect(repository.rejectReasons, <String?>[null]);
    });

    test('422 quoteNotActionable is refused as an unavailable quote', () async {
      repository.rejectAnswer = const Left<Failure, Unit>(
        ServerFailure(code: StoreRequestErrorCode.quoteNotActionable),
      );
      await cubit.load();
      StoreRequestActionRefused? refused;
      final StreamSubscription<StoreRequestState> sub = cubit.stream.listen((
        StoreRequestState s,
      ) {
        if (s is StoreRequestLoaded && s.notice is StoreRequestActionRefused) {
          refused ??= s.notice! as StoreRequestActionRefused;
        }
      });
      addTearDown(sub.cancel);

      await cubit.rejectQuote();

      expect(refused?.quoteUnavailable, isTrue);
      expect(repository.getCalls, 2, reason: 'refetched after the refusal');
    });

    test(
      'reject is not offered when request is not awaiting customer',
      () async {
        repository.details = <Either<Failure, StoreRequestDetails>>[
          const Right<Failure, StoreRequestDetails>(_pending),
        ];
        await cubit.load();

        await cubit.rejectQuote();

        expect(repository.rejectCalls, 0);
      },
    );
  });

  // -------------------------------------------------------------------------
  // cancel
  // -------------------------------------------------------------------------

  group('cancel', () {
    setUp(() {
      repository.details = <Either<Failure, StoreRequestDetails>>[
        const Right<Failure, StoreRequestDetails>(_pending),
        const Right<Failure, StoreRequestDetails>(_pending),
      ];
    });

    test('emits StoreRequestCancelled then refetches', () async {
      await cubit.load();
      final List<StoreRequestNotice> notices = <StoreRequestNotice>[];
      final StreamSubscription<StoreRequestState> sub = cubit.stream.listen((
        StoreRequestState s,
      ) {
        if (s is StoreRequestLoaded && s.notice != null) {
          notices.add(s.notice!);
        }
      });
      addTearDown(sub.cancel);

      await cubit.cancel();

      expect(repository.cancelCalls, 1);
      expect(notices.first, isA<StoreRequestCancelled>());
    });

    test('cancel is not offered when already quoted', () async {
      repository.details = <Either<Failure, StoreRequestDetails>>[
        const Right<Failure, StoreRequestDetails>(_quoted),
      ];
      await cubit.load();

      await cubit.cancel();

      expect(repository.cancelCalls, 0);
    });

    test(
      '422 notCancellable produces StoreRequestActionRefused(outdated: true)',
      () async {
        repository.cancelAnswer = const Left<Failure, Unit>(
          ServerFailure(code: StoreRequestErrorCode.notCancellable),
        );
        await cubit.load();
        final List<StoreRequestNotice> notices = <StoreRequestNotice>[];
        final StreamSubscription<StoreRequestState> sub = cubit.stream.listen((
          StoreRequestState s,
        ) {
          if (s is StoreRequestLoaded && s.notice != null) {
            notices.add(s.notice!);
          }
        });
        addTearDown(sub.cancel);

        await cubit.cancel();

        expect(notices, isNotEmpty);
        final StoreRequestActionRefused refused =
            notices.first as StoreRequestActionRefused;
        expect(refused.outdated, isTrue);
      },
    );
  });

  // -------------------------------------------------------------------------
  // realtime
  // -------------------------------------------------------------------------

  group('realtime', () {
    test('a NotificationCreated for this request triggers a refresh', () async {
      await cubit.load();

      realtime.emit(
        const NotificationCreated(
          type: 'ssm.store_request.quoted',
          entityType: 'store_request',
          entityId: '51',
        ),
      );
      await pumpEventQueue();

      expect(repository.getCalls, 2);
    });

    test(
      'a store_request type notification without an id still triggers refresh',
      () async {
        await cubit.load();

        realtime.emit(
          const NotificationCreated(type: 'ssm.store_request.rejected'),
        );
        await pumpEventQueue();

        expect(repository.getCalls, 2);
      },
    );

    test('a notification for a different request is ignored', () async {
      await cubit.load();

      realtime.emit(
        const NotificationCreated(
          type: 'ssm.store_request.quoted',
          entityType: 'store_request',
          entityId: '99', // different id
        ),
      );
      await pumpEventQueue();

      expect(repository.getCalls, 1, reason: 'no extra fetch for wrong id');
    });

    test('RealtimeReconnected triggers a refresh', () async {
      await cubit.load();

      realtime.emit(const RealtimeReconnected());
      await pumpEventQueue();

      expect(repository.getCalls, 2);
    });

    test('an unrelated notification is ignored', () async {
      await cubit.load();

      realtime.emit(
        const NotificationCreated(
          type: 'ssm.pharmacy.request_quoted',
          entityType: 'pharmacy_request',
          entityId: '13',
        ),
      );
      await pumpEventQueue();

      expect(repository.getCalls, 1);
    });

    test('ssm.store_request.rejected refetches and shows the reason', () async {
      repository.details = <Either<Failure, StoreRequestDetails>>[
        const Right<Failure, StoreRequestDetails>(_pending),
        const Right<Failure, StoreRequestDetails>(
          StoreRequestDetails(
            id: 51,
            status: StoreRequestStatus.rejected,
            rejectionReason: 'Out of stock',
          ),
        ),
      ];
      await cubit.load();

      realtime.emit(
        const NotificationCreated(
          type: 'ssm.store_request.rejected',
          entityType: 'store_request',
          entityId: '51',
        ),
      );
      await pumpEventQueue();

      expect(_loaded(cubit).request.status, StoreRequestStatus.rejected);
      expect(_loaded(cubit).request.rejectionReason, 'Out of stock');
    });
  });

  // -------------------------------------------------------------------------
  // foreground push (data-only)
  // -------------------------------------------------------------------------

  group('foreground push', () {
    late FakePushRepository push;

    setUp(() async {
      push = FakePushRepository();
      await cubit.close();
      cubit = StoreRequestCubit(
        requestId: 51,
        repository: repository,
        push: push,
      );
    });

    test('ssm.store_request.quoted for this request refetches it', () async {
      repository.details = <Either<Failure, StoreRequestDetails>>[
        const Right<Failure, StoreRequestDetails>(_pending),
        const Right<Failure, StoreRequestDetails>(_quoted),
      ];
      await cubit.load();

      push.foreground.add(
        const PushPayload(
          type: 'ssm.store_request.quoted',
          entityType: 'store_request',
          entityId: '51',
        ),
      );
      await pumpEventQueue();

      expect(repository.getCalls, 2);
      expect(_loaded(cubit).request.awaitsCustomer, isTrue);
    });

    test('a push about another request is ignored', () async {
      await cubit.load();

      push.foreground.add(
        const PushPayload(
          type: 'ssm.store_request.quoted',
          entityType: 'store_request',
          entityId: '52',
        ),
      );
      await pumpEventQueue();

      expect(repository.getCalls, 1);
    });

    test('an unrelated push is ignored', () async {
      await cubit.load();

      push.foreground.add(
        const PushPayload(
          type: 'ssm.order.status_changed',
          entityType: 'order',
          entityId: '51',
        ),
      );
      await pumpEventQueue();

      expect(repository.getCalls, 1);
    });
  });
}
