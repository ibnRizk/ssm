import 'dart:typed_data';

import 'package:equatable/equatable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/store_request_details.dart';

sealed class StoreRequestState extends Equatable {
  const StoreRequestState();

  @override
  List<Object?> get props => [];
}

final class StoreRequestLoading extends StoreRequestState {
  const StoreRequestLoading();
}

/// The first load failed.
final class StoreRequestError extends StoreRequestState {
  final Failure failure;

  const StoreRequestError(this.failure);

  @override
  List<Object?> get props => [failure];
}

final class StoreRequestLoaded extends StoreRequestState {
  final StoreRequestDetails request;
  final StoreRequestAction action;
  final StoreRequestPhotos photos;

  /// An online payment for the quote may have gone through but isn't
  /// confirmed: the quote can't be accepted for cash or rejected meanwhile,
  /// or the customer could pay twice.
  final bool paymentUnconfirmed;

  /// One-shot feedback; see [StoreRequestNotice].
  final StoreRequestNotice? notice;

  const StoreRequestLoaded({
    required this.request,
    this.action = StoreRequestAction.none,
    this.photos = const StoreRequestPhotosNotLoaded(),
    this.paymentUnconfirmed = false,
    this.notice,
  });

  /// Every change clears [notice] unless a new one is passed.
  StoreRequestLoaded copyWith({
    StoreRequestDetails? request,
    StoreRequestAction? action,
    StoreRequestPhotos? photos,
    bool? paymentUnconfirmed,
    StoreRequestNotice? notice,
  }) => StoreRequestLoaded(
    request: request ?? this.request,
    action: action ?? this.action,
    photos: photos ?? this.photos,
    paymentUnconfirmed: paymentUnconfirmed ?? this.paymentUnconfirmed,
    notice: notice,
  );

  bool get isBusy => action != StoreRequestAction.none;

  @override
  List<Object?> get props => [
    request,
    action,
    photos,
    paymentUnconfirmed,
    notice,
  ];
}

/// The customer's answer on its way.
enum StoreRequestAction { none, accepting, rejecting, cancelling }

sealed class StoreRequestPhotos extends Equatable {
  const StoreRequestPhotos();

  @override
  List<Object?> get props => [];
}

final class StoreRequestPhotosNotLoaded extends StoreRequestPhotos {
  const StoreRequestPhotosNotLoaded();
}

final class StoreRequestPhotosLoading extends StoreRequestPhotos {
  const StoreRequestPhotosLoading();
}

/// The photos that loaded, in order; one that failed is left out.
final class StoreRequestPhotosReady extends StoreRequestPhotos {
  final List<Uint8List> images;

  const StoreRequestPhotosReady(this.images);

  /// By identity — comparing images byte by byte on every emit is waste.
  @override
  List<Object?> get props => [
    for (final Uint8List bytes in images) identityHashCode(bytes),
  ];
}

/// None of the photos loaded.
final class StoreRequestPhotosFailed extends StoreRequestPhotos {
  final Failure failure;

  const StoreRequestPhotosFailed(this.failure);

  @override
  List<Object?> get props => [failure];
}

/// [seq] makes each notice distinct, so the same one twice still fires
/// the listener.
sealed class StoreRequestNotice extends Equatable {
  final int seq;

  const StoreRequestNotice(this.seq);

  @override
  List<Object?> get props => [seq];
}

/// The quote became order [orderId] — the screen opens its tracking.
final class StoreQuoteAccepted extends StoreRequestNotice {
  final int orderId;

  const StoreQuoteAccepted(super.seq, this.orderId);

  @override
  List<Object?> get props => [seq, orderId];
}

final class StoreQuoteRejected extends StoreRequestNotice {
  const StoreQuoteRejected(super.seq);
}

final class StoreRequestCancelled extends StoreRequestNotice {
  const StoreRequestCancelled(super.seq);
}

/// The answer wasn't taken. [outdated]: the request moved on meanwhile
/// (quote answered or expired, or already priced) — it was refetched.
/// [quoteUnavailable]: specifically 422 `store_request_quote_not_actionable`
/// — the quote can't be answered any more (expired, most often).
final class StoreRequestActionRefused extends StoreRequestNotice {
  final Failure failure;
  final bool outdated;
  final bool quoteUnavailable;

  const StoreRequestActionRefused(
    super.seq,
    this.failure, {
    required this.outdated,
    this.quoteUnavailable = false,
  });

  @override
  List<Object?> get props => [seq, failure, outdated, quoteUnavailable];
}

/// A pull-to-refresh failed; what's shown stays.
final class StoreRequestRefreshFailed extends StoreRequestNotice {
  final Failure failure;

  const StoreRequestRefreshFailed(super.seq, this.failure);

  @override
  List<Object?> get props => [seq, failure];
}
