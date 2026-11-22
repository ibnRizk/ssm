import 'dart:typed_data';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/api/api_endpoints.dart';
import 'package:ssm/core/error/exceptions.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/features/pharmacy/data/datasources/pharmacy_requests_remote_data_source.dart';
import 'package:ssm/features/pharmacy/data/models/pharmacy_request_details_model.dart';
import 'package:ssm/features/pharmacy/data/repos/pharmacy_requests_repository_impl.dart';
import 'package:ssm/features/pharmacy/domain/entities/pharmacy_request_details.dart';
import 'package:ssm/features/pharmacy/domain/repos/pharmacy_requests_repository.dart';

import '../../helpers/fake_dio_consumer.dart';

void main() {
  group('PharmacyRequestDetailsModel.fromJson', () {
    test('reads a quoted request, total_amount included', () {
      final PharmacyRequestDetails request =
          PharmacyRequestDetailsModel.fromJson(<String, dynamic>{
            'pharmacy_request': <String, dynamic>{
              'id': 13,
              'status': 'quoted',
              'status_label': 'تم التسعير',
              'request_text': 'Panadol',
              'medicine_summary': 'Panadol x2',
              'pharmacy_note': 'e2e',
              'medicine_amount': '90.00',
              'delivery_fee': '33',
              'total_amount': 123,
              'currency': 'SAR',
              'has_prescription': true,
              'pharmacy_store': <String, dynamic>{'id': 19, 'name': 'Al Dawaa'},
              'created_at': '2026-11-16T20:00:00Z',
            },
          });

      expect(request.id, 13);
      expect(request.status, PharmacyRequestStatus.quoted);
      expect(request.statusLabel!.resolve('en'), 'تم التسعير');
      expect(request.medicineSummary, 'Panadol x2');
      expect(request.medicineAmount, 90);
      expect(request.deliveryFee, 33);
      expect(request.total, 123);
      expect(request.hasPrescription, isTrue);
      expect(request.pharmacyName, 'Al Dawaa');
      expect(request.awaitsCustomer, isTrue);
      expect(request.createdAt, DateTime.utc(2026, 11, 16, 20).toLocal());
    });

    test('before the backend fix, a missing total is medicine + delivery', () {
      final PharmacyRequestDetails request =
          PharmacyRequestDetailsModel.fromJson(<String, dynamic>{
            'data': <String, dynamic>{
              'id': 1,
              'status': 'quoted',
              'medicine_amount': 85.5,
              'delivery_fee': 33,
              'total_amount': null,
            },
          });

      expect(request.totalAmount, isNull);
      expect(request.total, 118.5);
    });

    test('an attached order means accepted, whatever the status says', () {
      final PharmacyRequestDetails request =
          PharmacyRequestDetailsModel.fromJson(<String, dynamic>{
            'id': 1,
            'status': 'something_new',
            'order_id': 100090,
          });

      expect(request.status, PharmacyRequestStatus.accepted);
      expect(request.awaitsCustomer, isFalse);
    });

    test('an unknown status never offers an answer', () {
      final PharmacyRequestDetails request =
          PharmacyRequestDetailsModel.fromJson(<String, dynamic>{
            'id': 1,
            'status': 'something_new',
            'medicine_amount': 10,
          });

      expect(request.status, PharmacyRequestStatus.pending);
      expect(request.awaitsCustomer, isFalse);
    });

    test('maps each status family', () {
      const Map<String, PharmacyRequestStatus> wire =
          <String, PharmacyRequestStatus>{
            'pending': PharmacyRequestStatus.pending,
            'priced': PharmacyRequestStatus.quoted,
            'quote_accepted': PharmacyRequestStatus.accepted,
            'rejected': PharmacyRequestStatus.rejected,
            'customer_rejected': PharmacyRequestStatus.declined,
            'expired': PharmacyRequestStatus.cancelled,
          };
      wire.forEach((String value, PharmacyRequestStatus status) {
        expect(
          PharmacyRequestDetailsModel.statusFromWire(value),
          status,
          reason: value,
        );
      });
    });

    test('reads the pharmacy rejection reason', () {
      expect(
        PharmacyRequestDetailsModel.fromJson(<String, dynamic>{
          'id': 1,
          'status': 'rejected',
          'rejection_reason': 'Out of stock',
        }).rejectionReason,
        'Out of stock',
      );
    });

    test('throws ServerException without an id', () {
      expect(
        () => PharmacyRequestDetailsModel.fromJson(<String, dynamic>{
          'pharmacy_request': <String, dynamic>{'status': 'quoted'},
        }),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('PharmacyRequestDetailsModel.acceptanceFromJson', () {
    test('reads the new order id and total', () {
      expect(
        PharmacyRequestDetailsModel.acceptanceFromJson(<String, dynamic>{
          'order_id': '100090',
          'total': '123',
        }),
        const PharmacyQuoteAcceptance(orderId: 100090, total: 123),
      );
    });

    test('accepts the order nested under order', () {
      expect(
        PharmacyRequestDetailsModel.acceptanceFromJson(<String, dynamic>{
          'order': <String, dynamic>{'id': 7, 'order_amount': 50},
        }),
        const PharmacyQuoteAcceptance(orderId: 7, total: 50),
      );
    });

    test('throws ServerException without an order id', () {
      expect(
        () => PharmacyRequestDetailsModel.acceptanceFromJson(<String, dynamic>{
          'total': 1,
        }),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('PharmacyRequestsRepositoryImpl', () {
    late FakeDioConsumer consumer;
    late PharmacyRequestsRepository repository;

    setUp(() {
      consumer = FakeDioConsumer();
      repository = PharmacyRequestsRepositoryImpl(
        remote: PharmacyRequestsRemoteDataSourceImpl(consumer: consumer),
      );
    });

    test('details come from the request path', () async {
      consumer.response = <String, dynamic>{
        'pharmacy_request': <String, dynamic>{'id': 13, 'status': 'pending'},
      };

      await repository.getRequest(13);

      expect(consumer.lastVerb, 'GET');
      expect(consumer.lastPath, '/api/v1/customer/pharmacy-requests/13');
    });

    test('the prescription is fetched as bytes', () async {
      consumer.bytes = Uint8List.fromList(<int>[0x89, 0x50, 0x4E, 0x47]);

      final Either<Failure, Uint8List> result = await repository
          .getPrescription(13);

      expect(consumer.lastVerb, 'GET_BYTES');
      expect(consumer.lastPath, ApiEndpoints.pharmacyRequestPrescription(13));
      expect(result.getOrElse(() => Uint8List(0)), hasLength(4));
    });

    test('accept posts to accept-quote and answers the order', () async {
      consumer.response = <String, dynamic>{'order_id': 100090, 'total': 123};

      final Either<Failure, PharmacyQuoteAcceptance> result = await repository
          .acceptQuote(13);

      expect(consumer.lastVerb, 'POST');
      expect(
        consumer.lastPath,
        '/api/v1/customer/pharmacy-requests/13/accept-quote',
      );
      expect(
        result,
        const Right<Failure, PharmacyQuoteAcceptance>(
          PharmacyQuoteAcceptance(orderId: 100090, total: 123),
        ),
      );
    });

    test('reject posts to reject-quote', () async {
      consumer.response = <String, dynamic>{'message': 'ok'};

      final Either<Failure, Unit> result = await repository.rejectQuote(13);

      expect(
        consumer.lastPath,
        '/api/v1/customer/pharmacy-requests/13/reject-quote',
      );
      expect(result, const Right<Failure, Unit>(unit));
    });

    test('a 422 pharmacy_quote_not_actionable keeps its code', () async {
      consumer.error = const ServerException(
        message: 'Not actionable',
        code: pharmacyQuoteNotActionableCode,
      );

      final Either<Failure, PharmacyQuoteAcceptance> result = await repository
          .acceptQuote(13);

      expect(
        result.fold((Failure f) => f, (_) => null),
        const ServerFailure(
          message: 'Not actionable',
          code: pharmacyQuoteNotActionableCode,
        ),
      );
    });

    test("another customer's request is a NotFoundFailure", () async {
      consumer.error = const NotFoundException();

      final Either<Failure, PharmacyRequestDetails> result = await repository
          .getRequest(13);

      expect(
        result.fold((Failure f) => f, (_) => null),
        isA<NotFoundFailure>(),
      );
    });
  });
}
