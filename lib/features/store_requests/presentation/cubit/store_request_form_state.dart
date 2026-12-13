import 'package:equatable/equatable.dart';

import '../../../../core/delivery/delivery_point_status.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/media/picked_photo.dart';
import '../../../catalog/domain/entities/store.dart';
import '../../domain/entities/store_request.dart';

/// The request form for one store. Not a state union: the form stays on
/// screen through picking, submitting and failures, so those are fields.
class StoreRequestFormState extends Equatable {
  final Store store;

  /// Where it goes — a fresh GPS fix or a map pin, checked for [store].
  final DeliveryPointStatus delivery;

  /// Someone else receives it; null for the customer.
  final DeliveryRecipient? recipient;
  final List<PickedPhoto> photos;

  /// The camera or gallery is open.
  final bool picking;
  final bool submitting;

  /// Set once the backend accepted the request (HTTP 201).
  final StoreRequestReceipt? receipt;

  /// One-shot feedback; any later state clears it.
  final StoreRequestFormNotice? notice;

  const StoreRequestFormState({
    required this.store,
    this.delivery = const DeliveryPointLocating(),
    this.recipient,
    this.photos = const <PickedPhoto>[],
    this.picking = false,
    this.submitting = false,
    this.receipt,
    this.notice,
  });

  bool get canAddPhotos => photos.length < StoreRequestDraft.maxPhotos;

  bool get isBusy => picking || submitting;

  StoreRequestFormState copyWith({
    DeliveryPointStatus? delivery,
    DeliveryRecipient? Function()? recipient,
    List<PickedPhoto>? photos,
    bool? picking,
    bool? submitting,
    StoreRequestReceipt? receipt,
    StoreRequestFormNotice? notice,
  }) => StoreRequestFormState(
    store: store,
    delivery: delivery ?? this.delivery,
    recipient: recipient == null ? this.recipient : recipient(),
    photos: photos ?? this.photos,
    picking: picking ?? this.picking,
    submitting: submitting ?? this.submitting,
    receipt: receipt ?? this.receipt,
    notice: notice,
  );

  @override
  List<Object?> get props => [
    store,
    delivery,
    recipient,
    photos,
    picking,
    submitting,
    receipt,
    notice,
  ];
}

/// [seq] makes each notice distinct, so the same problem twice in a row is
/// still shown twice.
sealed class StoreRequestFormNotice extends Equatable {
  final int seq;

  const StoreRequestFormNotice(this.seq);

  @override
  List<Object?> get props => [seq];
}

/// The form isn't complete yet.
final class StoreRequestIncomplete extends StoreRequestFormNotice {
  final StoreRequestIssue issue;

  const StoreRequestIncomplete(super.seq, this.issue);

  @override
  List<Object?> get props => [seq, issue];
}

/// A picked photo wasn't attached — the backend would refuse it.
final class StoreRequestPhotoRejected extends StoreRequestFormNotice {
  final PhotoIssue issue;

  const StoreRequestPhotoRejected(super.seq, this.issue);

  @override
  List<Object?> get props => [seq, issue];
}

/// Picking or sending failed.
final class StoreRequestActionFailed extends StoreRequestFormNotice {
  final Failure failure;

  const StoreRequestActionFailed(super.seq, this.failure);

  @override
  List<Object?> get props => [seq, failure];
}
