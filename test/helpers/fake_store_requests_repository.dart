import 'dart:async';
import 'dart:typed_data';

import 'package:dartz/dartz.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/media/picked_photo.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request_details.dart';
import 'package:ssm/features/store_requests/domain/repos/store_requests_repository.dart';

/// For the "My requests" list: pages and single rows are answered from
/// what the test sets; the answers to a quote aren't used there.
class FakeStoreRequestsRepository implements StoreRequestsRepository {
  /// Answers by page number; a missing page answers an empty one.
  final Map<int, Either<Failure, StoreRequestsPage>> pages =
      <int, Either<Failure, StoreRequestsPage>>{};
  final List<int> pagesAsked = <int>[];
  final List<int> limitsAsked = <int>[];

  Either<Failure, StoreRequestDetails> detailsAnswer =
      const Right<Failure, StoreRequestDetails>(
        StoreRequestDetails(id: 9, status: StoreRequestStatus.pending),
      );
  final List<int> detailsAsked = <int>[];

  /// Holds every page answer while set.
  Completer<void>? pageGate;

  @override
  Future<Either<Failure, StoreRequestsPage>> getRequests({
    required int page,
    int limit = StoreRequestsRepository.pageSize,
  }) async {
    pagesAsked.add(page);
    limitsAsked.add(limit);
    await pageGate?.future;
    return pages[page] ??
        const Right<Failure, StoreRequestsPage>(
          StoreRequestsPage(requests: <StoreRequestDetails>[], totalSize: 0),
        );
  }

  @override
  Future<Either<Failure, StoreRequestDetails>> getRequest(int requestId) async {
    detailsAsked.add(requestId);
    return detailsAnswer;
  }

  @override
  Future<Either<Failure, Uint8List>> getImage(int requestId, int index) =>
      throw UnimplementedError();

  @override
  Future<Either<Failure, StoreQuoteAcceptance>> acceptQuote(
    int requestId, {
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<Either<Failure, Unit>> rejectQuote(int requestId, {String? reason}) =>
      throw UnimplementedError();

  @override
  Future<Either<Failure, Unit>> cancel(int requestId) =>
      throw UnimplementedError();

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
