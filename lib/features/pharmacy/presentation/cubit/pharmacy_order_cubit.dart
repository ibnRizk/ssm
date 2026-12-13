import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/delivery/delivery_point.dart';
import '../../../../core/delivery/delivery_point_repository.dart';
import '../../../../core/delivery/delivery_point_status.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/location/geo_point.dart';
import '../../../../core/location/location_repository.dart';
import '../../../catalog/domain/entities/catalog_category.dart';
import '../../../catalog/domain/entities/catalog_page.dart';
import '../../../catalog/domain/entities/store.dart';
import '../../../catalog/domain/repos/catalog_repository.dart';
import '../../domain/entities/pharmacy_request.dart';
import '../../domain/entities/prescription_image.dart';
import '../../domain/repos/pharmacy_repository.dart';
import 'pharmacy_order_state.dart';

/// Screen-scoped (one per pharmacy-order route). The request text lives in
/// the screen's text field and is handed to [submit].
///
/// The medicine goes to a one-time location — the GPS fix, read as the
/// screen opens, or a pin the customer drops — checked by the server for
/// the chosen pharmacy (zone, address in words). Saved addresses are gone.
class PharmacyOrderCubit extends Cubit<PharmacyOrderState> {
  final PharmacyRepository pharmacyRepository;
  final CatalogRepository catalogRepository;
  final DeliveryPointRepository deliveryPointRepository;
  final LocationRepository locationRepository;

  PharmacyOrderCubit({
    required this.pharmacyRepository,
    required this.catalogRepository,
    required this.deliveryPointRepository,
    required this.locationRepository,
  }) : super(const PharmacyOrderState());

  /// The backend's store category for pharmacies; only its stores are
  /// offered, so a restaurant or bakery can't be picked.
  static const int pharmacyCategoryId = CatalogCategory.pharmacyId;

  /// One generous page covers a zone; there's no paging in a picker sheet.
  static const int pharmaciesPageSize = 50;

  int _noticeSeq = 0;

  /// Bumped per location attempt, so a slow answer for a spot (or a
  /// pharmacy) the customer has since changed is dropped.
  int _locationSeq = 0;

  /// The last spot asked for — checked again when the pharmacy changes.
  (GeoPoint, DeliveryPointSource)? _spot;

  /// Whether the GPS read for this screen has been started.
  bool _located = false;

  /// Fetches the pharmacies, and starts reading the location alongside.
  /// Keeps the chosen pharmacy when it's still offered.
  Future<void> loadOptions() async {
    emit(state.copyWith(options: const PharmacyOptionsLoading()));
    final Future<void> locating = _located
        ? Future<void>.value()
        : useCurrentLocation();
    _located = true;
    final Either<Failure, CatalogPage<Store>> stores = await catalogRepository
        .getCategoryStores(
          categoryId: pharmacyCategoryId,
          page: 1,
          pageSize: pharmaciesPageSize,
        );
    if (isClosed) return;
    stores.fold(
      (Failure failure) =>
          emit(state.copyWith(options: PharmacyOptionsError(failure))),
      (CatalogPage<Store> page) {
        final List<Store> pharmacies = page.items;
        final bool keep = pharmacies.any((Store s) => s.id == state.pharmacyId);
        emit(
          PharmacyOrderState(
            options: PharmacyOptionsLoaded(pharmacies: pharmacies),
            pharmacyId: keep ? state.pharmacyId : null,
            delivery: keep ? state.delivery : _unchecked(state.delivery),
            recipient: state.recipient,
            prescription: state.prescription,
            picking: state.picking,
            submitting: state.submitting,
            receipt: state.receipt,
          ),
        );
      },
    );
    await locating;
  }

  /// A new pharmacy needs the location checked against its zone.
  Future<void> selectPharmacy(int storeId) async {
    if (storeId == state.pharmacyId) return;
    emit(state.copyWith(pharmacyId: storeId));
    if (_spot case (final GeoPoint point, final DeliveryPointSource source)) {
      await _check(point, source);
    }
  }

  /// Deliver to where the device is now.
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
    _spot = (point, source);
    final int? pharmacyId = state.pharmacyId;
    // No pharmacy yet: the spot waits for one.
    if (pharmacyId == null) {
      emit(state.copyWith(delivery: const DeliveryPointNone()));
      return;
    }
    emit(state.copyWith(delivery: const DeliveryPointLocating()));
    final Either<Failure, DeliveryPoint> result = await deliveryPointRepository
        .check(storeId: pharmacyId, point: point);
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

  /// A location checked for a pharmacy that's no longer offered doesn't
  /// count; a GPS failure still does.
  static DeliveryPointStatus _unchecked(DeliveryPointStatus status) =>
      status is DeliveryPointReady ? const DeliveryPointNone() : status;

  /// Attaches a photo from [source]. One the backend would refuse (too
  /// large, wrong type) isn't attached; the customer is told why instead.
  Future<void> pickPrescription(PrescriptionSource source) async {
    if (state.picking || state.submitting) return;
    emit(state.copyWith(picking: true));
    final Either<Failure, PrescriptionImage?> result = await pharmacyRepository
        .pickPrescription(source);
    if (isClosed) return;
    result.fold(
      (Failure failure) => emit(
        state.copyWith(
          picking: false,
          notice: PharmacyActionFailed(++_noticeSeq, failure),
        ),
      ),
      (PrescriptionImage? image) {
        final PrescriptionImageIssue? issue = image?.issue;
        if (image == null) {
          emit(state.copyWith(picking: false));
        } else if (issue != null) {
          emit(
            state.copyWith(
              picking: false,
              notice: PrescriptionRejected(++_noticeSeq, issue),
            ),
          );
        } else {
          emit(state.copyWith(picking: false, prescription: image));
        }
      },
    );
  }

  void removePrescription() {
    if (state.submitting) return;
    emit(state.copyWith(clearPrescription: true));
  }

  /// Sends the request, or says what's missing. Ignored while sending, and
  /// once sent.
  Future<void> submit(String requestText) async {
    if (state.submitting || state.receipt != null) return;
    final PharmacyRequestIssue? issue = _issue(requestText);
    if (issue != null) {
      emit(state.copyWith(notice: PharmacyIncomplete(++_noticeSeq, issue)));
      return;
    }
    final DeliveryPoint point = state.delivery.point!;
    final DeliveryRecipient? recipient = state.recipient;
    final String text = requestText.trim();
    final PharmacyRequestDraft draft = PharmacyRequestDraft(
      pharmacyStoreId: state.pharmacyId!,
      requestText: text.isEmpty ? null : text,
      prescription: state.prescription,
      recipientName: recipient?.name ?? point.contactPersonName,
      recipientPhone: recipient?.phone ?? point.contactPersonNumber,
      deliveryAddress: point.address,
      location: point.location,
    );

    emit(state.copyWith(submitting: true));
    final Either<Failure, PharmacyRequestReceipt> result =
        await pharmacyRepository.submit(draft);
    if (isClosed) return;
    emit(
      result.fold(
        (Failure failure) => state.copyWith(
          submitting: false,
          notice: PharmacyActionFailed(++_noticeSeq, failure),
        ),
        (PharmacyRequestReceipt receipt) =>
            state.copyWith(submitting: false, receipt: receipt),
      ),
    );
  }

  PharmacyRequestIssue? _issue(String requestText) {
    if (state.selectedPharmacy == null) return PharmacyRequestIssue.noPharmacy;
    // Checked for this very pharmacy — another's zone says nothing.
    if (state.delivery.point?.storeId != state.pharmacyId) {
      return PharmacyRequestIssue.noDeliveryLocation;
    }
    if (!PharmacyRequestDraft.hasContent(
      requestText: requestText,
      prescription: state.prescription,
    )) {
      return PharmacyRequestIssue.noContent;
    }
    return null;
  }
}
