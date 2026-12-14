import 'package:equatable/equatable.dart';

import '../../../../core/utils/localized_text.dart';

/// Where a store request stands. Read leniently from the backend's
/// `status` — see `StoreRequestModels.statusFromWire`.
enum StoreRequestStatus {
  /// Sent; the store hasn't priced it yet. The customer may cancel.
  pending,

  /// Priced — waiting for the customer to accept or reject the quote.
  quoted,

  /// The customer accepted; an order now carries it.
  accepted,

  /// The store declined the request.
  rejected,

  /// The customer turned the quote down.
  declined,

  /// Cancelled by the customer, or the quote expired.
  cancelled,
}

/// `GET /customer/store-requests/{id}`, or one row of the list.
class StoreRequestDetails extends Equatable {
  final int id;
  final StoreRequestStatus status;

  /// The server's own wording of [status], when it sent one.
  final LocalizedText? statusLabel;
  final int? storeId;
  final String? storeName;
  final String? storeLogoUrl;
  final String? requestText;

  /// How many photos the customer attached (fetched one by one).
  final int imagesCount;

  /// The `{index}` of each photo as the server numbers it, read from the
  /// image URLs in the details answer; empty when it sent none — see
  /// [photoIndexes].
  final List<int> imageIndexes;

  /// What the store will deliver, e.g. "2 kg tomatoes 12.00".
  final String? quoteSummary;
  final String? merchantNote;

  /// Why the store declined, when it said.
  final String? rejectionReason;
  final double? itemsAmount;
  final double? deliveryFee;

  /// Items + delivery — the exact amount the order is created with.
  final double? totalAmount;
  final String currency;

  /// After this the quote can't be accepted any more.
  final DateTime? quoteExpiresAt;
  final String? deliveryAddress;

  /// Set once the quote was accepted.
  final int? orderId;
  final DateTime? createdAt;

  const StoreRequestDetails({
    required this.id,
    required this.status,
    this.statusLabel,
    this.storeId,
    this.storeName,
    this.storeLogoUrl,
    this.requestText,
    this.imagesCount = 0,
    this.imageIndexes = const <int>[],
    this.quoteSummary,
    this.merchantNote,
    this.rejectionReason,
    this.itemsAmount,
    this.deliveryFee,
    this.totalAmount,
    this.currency = 'SAR',
    this.quoteExpiresAt,
    this.deliveryAddress,
    this.orderId,
    this.createdAt,
  });

  /// The quote is the customer's to accept or reject. A lapsed quote is
  /// left to the server to refuse — the device clock may be off.
  bool get awaitsCustomer =>
      status == StoreRequestStatus.quoted && orderId == null;

  /// Only before the store priced it.
  bool get canCancel => status == StoreRequestStatus.pending && orderId == null;

  /// The server's total; else items + delivery when both are known.
  double? get total =>
      totalAmount ??
      (itemsAmount != null && deliveryFee != null
          ? itemsAmount! + deliveryFee!
          : null);

  bool get hasQuote => itemsAmount != null || total != null;

  /// The `{index}` to fetch each photo by: the server's own numbering when
  /// it sent image URLs, else 0 … [imagesCount] − 1.
  List<int> get photoIndexes => imageIndexes.isNotEmpty
      ? imageIndexes
      : List<int>.generate(imagesCount, (int i) => i);

  @override
  List<Object?> get props => [
    id,
    status,
    statusLabel,
    storeId,
    storeName,
    storeLogoUrl,
    requestText,
    imagesCount,
    imageIndexes,
    quoteSummary,
    merchantNote,
    rejectionReason,
    itemsAmount,
    deliveryFee,
    totalAmount,
    currency,
    quoteExpiresAt,
    deliveryAddress,
    orderId,
    createdAt,
  ];
}

/// One page of `GET /customer/store-requests` — the customer's requests,
/// newest first.
class StoreRequestsPage extends Equatable {
  final List<StoreRequestDetails> requests;

  /// Requests across every page.
  final int totalSize;

  const StoreRequestsPage({required this.requests, required this.totalSize});

  /// Whether more remain after [loaded] rows. An empty page ends the list
  /// even if [totalSize] disagrees, so a miscount can't loop.
  bool hasMoreAfter(int loaded) => requests.isNotEmpty && loaded < totalSize;

  @override
  List<Object?> get props => [requests, totalSize];
}

/// The order an accepted quote became.
class StoreQuoteAcceptance extends Equatable {
  final int orderId;
  final double? total;

  const StoreQuoteAcceptance({required this.orderId, this.total});

  @override
  List<Object?> get props => [orderId, total];
}
