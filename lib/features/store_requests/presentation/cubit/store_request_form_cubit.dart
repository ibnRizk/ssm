import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/delivery/delivery_point.dart';
import '../../../../core/delivery/delivery_point_repository.dart';
import '../../../../core/delivery/delivery_point_status.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/location/geo_point.dart';
import '../../../../core/location/location_repository.dart';
import '../../../../core/media/picked_photo.dart';
import '../../../../core/utils/uuid.dart';
import '../../../catalog/domain/entities/store.dart';
import '../../domain/entities/store_request.dart';
import '../../domain/repos/store_requests_repository.dart';
import 'store_request_form_state.dart';

/// Screen-scoped (one per store-request route). The request text and note
/// live in the screen's text fields and are handed to [submit].
///
/// It goes to a one-time location — the GPS fix, read as the screen opens,
/// or a pin the customer drops — checked by the server for [Store] (zone,
/// address in words, delivery fee).
class StoreRequestFormCubit extends Cubit<StoreRequestFormState> {
  final StoreRequestsRepository repository;
  final DeliveryPointRepository deliveryPointRepository;
  final LocationRepository locationRepository;
  final String Function() newIdempotencyKey;

  StoreRequestFormCubit({
    required Store store,
    required this.repository,
    required this.deliveryPointRepository,
    required this.locationRepository,
    this.newIdempotencyKey = uuidV4,
  }) : super(StoreRequestFormState(store: store));

  int _noticeSeq = 0;

  /// Bumped per location attempt, so a slow answer for a spot the customer
  /// has since changed is dropped.
  int _locationSeq = 0;

  /// The key of a send whose outcome is unknown (timeout, dropped link) —
  /// kept for the retry, so a request that did land isn't sent twice.
  String? _pendingKey;

  /// Deliver to where the device is now. Also the screen's first step.
  Future<void> useCurrentLocation() async {
    final int seq = ++_locationSeq;
    emit(state.copyWith(delivery: const DeliveryPointLocating()));
    final Either<Failure, GeoPoint> fix = await locationRepository
        .getCurrentLocation();
    if (isClosed || seq != _locationSeq) return;
    await fix.fold(
      (Failure failure) async =>
          emit(state.copyWith(delivery: DeliveryPointFailed(failure))),
      (GeoPoint point) =>
          _check(point, DeliveryPointSource.currentLocation, seq: seq),
    );
  }

  /// Deliver to a spot the customer dropped on the map.
  Future<void> usePin(GeoPoint point) =>
      _check(point, DeliveryPointSource.mapPin);

  /// Someone else receives it; null for the customer themselves.
  void setRecipient(DeliveryRecipient? recipient) =>
      emit(state.copyWith(recipient: () => recipient));

  Future<void> _check(
    GeoPoint point,
    DeliveryPointSource source, {
    int? seq,
  }) async {
    final int current = seq ?? ++_locationSeq;
    emit(state.copyWith(delivery: const DeliveryPointLocating()));
    final Either<Failure, DeliveryPoint> result = await deliveryPointRepository
        .check(storeId: state.store.id, point: point);
    if (isClosed || current != _locationSeq) return;
    emit(
      state.copyWith(
        delivery: result.fold(
          DeliveryPointFailed.new,
          (DeliveryPoint checked) => DeliveryPointReady(checked, source),
        ),
      ),
    );
  }

  /// Attaches photos from [source], up to the backend's limit. One it would
  /// refuse (too large, wrong type) isn't attached; the customer is told.
  Future<void> pickPhotos(PhotoSource source) async {
    if (state.isBusy || !state.canAddPhotos) return;
    emit(state.copyWith(picking: true));
    final Either<Failure, List<PickedPhoto>> result = await repository
        .pickPhotos(
          source,
          limit: StoreRequestDraft.maxPhotos - state.photos.length,
        );
    if (isClosed) return;
    result.fold(
      (Failure failure) => emit(
        state.copyWith(
          picking: false,
          notice: StoreRequestActionFailed(++_noticeSeq, failure),
        ),
      ),
      (List<PickedPhoto> picked) {
        PhotoIssue? issueOf(PickedPhoto p) =>
            p.issueFor(maxBytes: StoreRequestDraft.maxPhotoBytes);
        final PhotoIssue? issue = picked
            .map(issueOf)
            .whereType<PhotoIssue>()
            .firstOrNull;
        emit(
          state.copyWith(
            picking: false,
            photos: <PickedPhoto>[
              ...state.photos,
              for (final PickedPhoto p in picked)
                if (issueOf(p) == null) p,
            ].take(StoreRequestDraft.maxPhotos).toList(growable: false),
            notice: issue == null
                ? null
                : StoreRequestPhotoRejected(++_noticeSeq, issue),
          ),
        );
      },
    );
  }

  void removePhoto(PickedPhoto photo) {
    if (state.submitting) return;
    emit(
      state.copyWith(
        photos: <PickedPhoto>[
          for (final PickedPhoto p in state.photos)
            if (p != photo) p,
        ],
      ),
    );
  }

  /// Sends the request, or says what's missing. Ignored while sending, and
  /// once sent.
  Future<void> submit(String requestText, {String? deliveryNote}) async {
    if (state.isBusy || state.receipt != null) return;
    final StoreRequestIssue? issue = _issue(requestText);
    if (issue != null) {
      emit(
        state.copyWith(notice: StoreRequestIncomplete(++_noticeSeq, issue)),
      );
      return;
    }
    final DeliveryPoint point = state.delivery.point!;
    final DeliveryRecipient? recipient = state.recipient;
    final String text = requestText.trim();
    final StoreRequestDraft draft = StoreRequestDraft(
      storeId: state.store.id,
      requestText: text.isEmpty ? null : text,
      photos: state.photos,
      deliveryAddress: point.address,
      location: point.location,
      recipientName: recipient?.name ?? point.contactPersonName,
      recipientPhone: recipient?.phone ?? point.contactPersonNumber,
      deliveryNote: deliveryNote,
    );
    final String key = _pendingKey ??= newIdempotencyKey();

    emit(state.copyWith(submitting: true));
    final Either<Failure, StoreRequestReceipt> result = await repository
        .submit(draft, idempotencyKey: key);
    if (!result.fold(_outcomeUnknown, (_) => false)) _pendingKey = null;
    if (isClosed) return;
    emit(
      result.fold(
        (Failure failure) => state.copyWith(
          submitting: false,
          notice: StoreRequestActionFailed(++_noticeSeq, failure),
        ),
        (StoreRequestReceipt receipt) =>
            state.copyWith(submitting: false, receipt: receipt),
      ),
    );
  }

  StoreRequestIssue? _issue(String requestText) {
    // Checked for this very store — another's zone says nothing.
    if (state.delivery.point?.storeId != state.store.id) {
      return StoreRequestIssue.noDeliveryLocation;
    }
    if (!StoreRequestDraft.hasContent(
      requestText: requestText,
      photos: state.photos,
    )) {
      return StoreRequestIssue.noContent;
    }
    return null;
  }

  /// The request may or may not exist — keep the key for the retry.
  static bool _outcomeUnknown(Failure failure) => switch (failure) {
    NetworkFailure() => true,
    ServerFailure(:final String? code) => code == null,
    _ => false,
  };
}
