import 'package:equatable/equatable.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/pagination/load_more_status.dart';
import '../../domain/entities/store_request_details.dart';

export '../../../../core/pagination/load_more_status.dart';

sealed class StoreRequestsListState extends Equatable {
  const StoreRequestsListState();

  @override
  List<Object?> get props => [];
}

final class StoreRequestsListLoading extends StoreRequestsListState {
  const StoreRequestsListLoading();
}

/// The first page couldn't be fetched.
final class StoreRequestsListError extends StoreRequestsListState {
  final Failure failure;

  const StoreRequestsListError(this.failure);

  @override
  List<Object?> get props => [failure];
}

final class StoreRequestsListLoaded extends StoreRequestsListState {
  /// Newest first, de-duplicated across pages.
  final List<StoreRequestDetails> requests;

  /// The last page fetched (1-based).
  final int page;
  final bool hasMore;
  final LoadMoreStatus loadMore;

  const StoreRequestsListLoaded({
    required this.requests,
    required this.page,
    required this.hasMore,
    this.loadMore = const LoadMoreIdle(),
  });

  StoreRequestsListLoaded copyWith({
    List<StoreRequestDetails>? requests,
    int? page,
    bool? hasMore,
    LoadMoreStatus? loadMore,
  }) => StoreRequestsListLoaded(
    requests: requests ?? this.requests,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    loadMore: loadMore ?? this.loadMore,
  );

  bool contains(int requestId) =>
      requests.any((StoreRequestDetails r) => r.id == requestId);

  @override
  List<Object?> get props => [requests, page, hasMore, loadMore];
}
