import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/delivery/delivery_point.dart';
import '../../../../core/delivery/delivery_point_status.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/location/geo_point.dart';
import '../../../../core/location/location_repository.dart';
import '../../../../core/maps/map_place.dart';
import '../../../../core/maps/maps_repository.dart';
import '../../../../core/media/picked_photo.dart';
import '../../../catalog/domain/entities/catalog_category.dart';
import '../../../catalog/domain/entities/catalog_page.dart';
import '../../../catalog/domain/entities/store.dart';
import '../../../catalog/domain/repos/catalog_repository.dart';
import '../../domain/entities/pharmacy_request.dart';
import '../../domain/entities/prescription_image.dart';
import '../../domain/repos/pharmacy_repository.dart';
import 'pharmacy_order_state.dart';

/// Screen-scoped (one per pharmacy-order route). The request text and the
/// typed pharmacy name live in the screen's fields and are handed to
/// [submit].
///
/// The medicine goes to a one-time location — the GPS fix, read as the
/// screen opens, or a pin the customer drops. No pharmacy is needed: the
/// server offers the request to the courier nearest that location.
class PharmacyOrderCubit extends Cubit<PharmacyOrderState> {
  final PharmacyRepository pharmacyRepository;
  final CatalogRepository catalogRepository;
  final LocationRepository locationRepository;
  final MapsRepository mapsRepository;

  PharmacyOrderCubit({
    required this.pharmacyRepository,
    required this.catalogRepository,
    required this.locationRepository,
    required this.mapsRepository,
  }) : super(const PharmacyOrderState());

  /// The backend's store category for pharmacies; only its stores are
  /// offered, so a restaurant or bakery can't be picked.
  static const int pharmacyCategoryId = CatalogCategory.pharmacyId;

  /// One generous page covers a zone; there's no paging in a picker sheet.
  static const int pharmaciesPageSize = 50;

  /// How long the address in words may hold the location up.
  static const Duration addressTimeout = Duration(seconds: 6);

  int _noticeSeq = 0;

  /// Bumped per location attempt, so a slow answer for a spot the customer
  /// has since changed is dropped.
  int _locationSeq = 0;

  /// The list behind the optional "from the list" picker. The form works
  /// without it.
  Future<void> loadOptions() async {
    emit(state.copyWith(options: const PharmacyOptionsLoading()));
    final Either<Failure, CatalogPage<Store>> stores = await catalogRepository
        .getCategoryStores(
          categoryId: pharmacyCategoryId,
          page: 1,
          pageSize: pharmaciesPageSize,
        );
    if (isClosed) return;
    emit(
      state.copyWith(
        options: stores.fold(
          PharmacyOptionsError.new,
          (CatalogPage<Store> page) =>
              PharmacyOptionsLoaded(pharmacies: page.items),
        ),
      ),
    );
  }

  /// Null goes back to any pharmacy.
  void selectPharmacy(Store? pharmacy) =>
      emit(state.copyWith(pharmacy: () => pharmacy));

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
      (GeoPoint point) => _use(point, DeliveryPointSource.currentLocation, seq),
    );
  }

  /// Deliver to a spot the customer dropped on the map, named already when
  /// the map could.
  Future<void> usePin(ResolvedPlace place) => _use(
    place.point,
    DeliveryPointSource.mapPin,
    ++_locationSeq,
    address: place.address,
  );

  /// Someone else receives it; null for the customer themselves.
  void setRecipient(DeliveryRecipient? recipient) =>
      emit(state.copyWith(recipient: () => recipient));

  /// The server requires an address, so a spot that can't be named goes by
  /// its coordinates.
  Future<void> _use(
    GeoPoint point,
    DeliveryPointSource source,
    int seq, {
    String? address,
  }) async {
    String? named = address;
    if (named == null) {
      emit(state.copyWith(delivery: const DeliveryPointLocating()));
      final Either<Failure, String> lookup = await mapsRepository
          .addressAt(point)
          .timeout(addressTimeout, onTimeout: () => const Left(NetworkFailure()));
      if (isClosed || seq != _locationSeq) return;
      named = lookup.fold((_) => null, (String found) => found);
    }
    emit(
      state.copyWith(
        delivery: DeliverySpotReady(
          DeliverySpot(
            address: named ?? '${point.latitude}, ${point.longitude}',
            location: point,
          ),
          source,
        ),
      ),
    );
  }

  /// Attaches a photo from [source]. One the backend would refuse (too
  /// large, wrong type) isn't attached; the customer is told why instead.
  Future<void> pickPrescription(PhotoSource source) async {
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
  /// once sent. [pharmacyName] is what the customer typed; a pharmacy picked
  /// from the list wins over it.
  Future<void> submit(String requestText, {String pharmacyName = ''}) async {
    if (state.submitting || state.receipt != null) return;
    final DeliverySpot? spot = state.delivery.spot;
    final PharmacyRequestIssue? issue =
        !PharmacyRequestDraft.hasContent(
          requestText: requestText,
          prescription: state.prescription,
        )
        ? PharmacyRequestIssue.noContent
        : spot == null
        ? PharmacyRequestIssue.noDeliveryLocation
        : null;
    if (spot == null || issue != null) {
      emit(state.copyWith(notice: PharmacyIncomplete(++_noticeSeq, issue!)));
      return;
    }
    final DeliveryRecipient? recipient = state.recipient;
    final String text = requestText.trim();
    final String name = pharmacyName.trim();
    final PharmacyRequestDraft draft = PharmacyRequestDraft(
      pharmacyStoreId: state.pharmacy?.id,
      pharmacyName: state.pharmacy != null || name.isEmpty ? null : name,
      requestText: text.isEmpty ? null : text,
      prescription: state.prescription,
      recipientName: recipient?.name,
      recipientPhone: recipient?.phone,
      deliveryAddress: spot.address,
      location: spot.location,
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
}
