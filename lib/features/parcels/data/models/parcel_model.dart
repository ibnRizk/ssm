import '../../../../core/api/json_readers.dart';
import '../../../../core/error/exceptions.dart';
import '../../../../core/location/geo_point.dart';
import '../../../../core/utils/localized_text.dart';
import '../../domain/entities/parcel.dart';

/// One entry of `GET /customer/parcels` → `{ "data": [...], "total_size" }`.
///
/// The backend names the status and reference `parcel_status` and
/// `parcel_tracking_number` (as its realtime event does); the older
/// `status` / `tracking_number` spellings are still accepted.
class ParcelModel extends Parcel {
  const ParcelModel({
    required super.id,
    required super.reference,
    required super.status,
    required super.paymentType,
    required super.codAmount,
    required super.deliveryFee,
    required super.currency,
    super.dropoffLocation,
    super.deliveryAddress,
    super.updatedAt,
    super.statusLabel,
    super.trackingSteps,
  });

  /// Null for an entry without an id — it can't be tracked or updated.
  static ParcelModel? tryFromJson(dynamic json) {
    if (json is! Map) return null;
    final int? id = jsonInt(json['id']) ?? jsonInt(json['parcel_id']);
    if (id == null) return null;
    final double? latitude = jsonDouble(json['latitude']);
    final double? longitude = jsonDouble(json['longitude']);
    return ParcelModel(
      id: id,
      reference: referenceFromJson(json, id),
      status: statusFromWire(
        jsonString(json['parcel_status']) ?? jsonString(json['status']),
      ),
      paymentType: jsonString(json['payment_type'])?.toUpperCase() == 'COD'
          ? ParcelPaymentType.cod
          : ParcelPaymentType.prepaid,
      codAmount: jsonDouble(json['cod_amount']) ?? 0,
      deliveryFee: jsonDouble(json['customer_delivery_fee']) ?? 0,
      currency: jsonString(json['customer_delivery_fee_currency']) ?? 'SAR',
      dropoffLocation: latitude == null || longitude == null
          ? null
          : GeoPoint(latitude: latitude, longitude: longitude),
      deliveryAddress: jsonString(json['delivery_address']),
      updatedAt: DateTime.tryParse(jsonString(json['updated_at']) ?? ''),
      statusLabel: jsonLocalizedText(json['status_label']),
      trackingSteps: stepsFromJson(json['tracking_steps']),
    );
  }

  /// The customer-facing reference, **without** a leading `#` — the
  /// `parcels_shipment_reference` translation adds one ("Shipment #22").
  /// Falls back to the bare id.
  static String referenceFromJson(Map<dynamic, dynamic> json, int id) {
    final String? raw =
        jsonString(json['parcel_tracking_number']) ??
        jsonString(json['tracking_number']) ??
        jsonString(json['parcel_number']) ??
        jsonString(json['reference']) ??
        jsonString(json['code']);
    final String stripped = (raw ?? '').replaceFirst(RegExp(r'^#+'), '').trim();
    return stripped.isEmpty ? '$id' : stripped;
  }

  /// `tracking_steps: [{ status, label, done, current, at }]`. Steps
  /// without a usable label are skipped.
  static List<ParcelTrackingStep> stepsFromJson(dynamic json) {
    if (json is! List) return const <ParcelTrackingStep>[];
    return json
        .map((dynamic step) {
          if (step is! Map) return null;
          final LocalizedText? label = jsonLocalizedText(step['label']);
          if (label == null) return null;
          return ParcelTrackingStep(
            status: jsonString(step['status']),
            label: label,
            done: jsonBool(step['done']) ?? false,
            current: jsonBool(step['current']) ?? false,
            at: DateTime.tryParse(jsonString(step['at']) ?? '')?.toLocal(),
          );
        })
        .whereType<ParcelTrackingStep>()
        .toList(growable: false);
  }

  /// `GET /customer/parcels/{id}` → `{ "data": {...} }`; a bare object is
  /// accepted too. Throws [ServerException] when there's no parcel with an
  /// id in it.
  static ParcelModel fromDetailJson(dynamic json) {
    final dynamic data = json is Map && json['data'] is Map
        ? json['data']
        : json;
    return tryFromJson(data) ?? (throw const ServerException());
  }

  /// Throws [ServerException] when the body has no `data` list.
  static List<ParcelModel> listFromJson(dynamic json) {
    final dynamic data = json is Map ? json['data'] : null;
    if (data is! List) throw const ServerException();
    return data
        .map(ParcelModel.tryFromJson)
        .whereType<ParcelModel>()
        .toList(growable: false);
  }

  /// The documented warehouse statuses (`ARRIVED_AT_WAREHOUSE`,
  /// `OUT_FOR_DELIVERY`, `FAILED_DELIVERY`, `RETURNED_TO_WAREHOUSE`,
  /// `DELIVERED`) plus older spellings. Anything unrecognised reads as
  /// [ParcelStatus.processing] — never as a later stage than it is.
  static ParcelStatus statusFromWire(String? value) =>
      switch (value?.toLowerCase()) {
        'delivered' || 'completed' => ParcelStatus.delivered,
        'failed_delivery' ||
        'delivery_failed' ||
        'failed' => ParcelStatus.failedDelivery,
        'returned_to_warehouse' ||
        'returned' => ParcelStatus.returnedToWarehouse,
        'out_for_delivery' ||
        'picked_up' ||
        'driver_assigned' ||
        'driver_accepted' ||
        'assigned' ||
        'dispatched' ||
        'dispatching' ||
        'on_the_way' => ParcelStatus.outForDelivery,
        'at_warehouse' ||
        'arrived_at_warehouse' ||
        'in_warehouse' ||
        'received' ||
        'received_at_warehouse' ||
        'arrived' ||
        'ready_for_delivery' ||
        'awaiting_location' => ParcelStatus.atWarehouse,
        _ => ParcelStatus.processing,
      };
}
