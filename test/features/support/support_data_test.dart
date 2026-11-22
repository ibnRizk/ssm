import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/api/api_endpoints.dart';
import 'package:ssm/core/error/exceptions.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/features/support/data/datasources/support_remote_data_source.dart';
import 'package:ssm/features/support/data/models/support_info_model.dart';
import 'package:ssm/features/support/data/repos/support_repository_impl.dart';
import 'package:ssm/features/support/domain/entities/support_info.dart';

import '../../helpers/fake_dio_consumer.dart';

void main() {
  group('SupportInfoModel.fromJson', () {
    test('reads every field of the documented body', () {
      final SupportInfo info = SupportInfoModel.fromJson(<String, dynamic>{
        'business_name': 'SSM',
        'phone': '+966920000000',
        'whatsapp': '+966551234567',
        'email': 'support@ssm-sa.com',
        'address': 'Riyadh',
        'working_hours': 'Daily 9 AM – 11 PM',
        'faqs': <dynamic>[
          <String, dynamic>{
            'question': 'How do I track my order?',
            'answer': 'From My Orders.',
          },
        ],
      }, languageCode: 'en');

      expect(
        info,
        const SupportInfo(
          businessName: 'SSM',
          phone: '+966920000000',
          whatsapp: '+966551234567',
          email: 'support@ssm-sa.com',
          address: 'Riyadh',
          workingHours: 'Daily 9 AM – 11 PM',
          faqs: <SupportFaq>[
            SupportFaq(
              question: 'How do I track my order?',
              answer: 'From My Orders.',
            ),
          ],
        ),
      );
      expect(info.hasContact, isTrue);
      expect(info.isEmpty, isFalse);
    });

    test('empty fields are absent and faqs [] is no FAQ', () {
      final SupportInfo info = SupportInfoModel.fromJson(<String, dynamic>{
        'data': <String, dynamic>{
          'business_name': 'SSM',
          'phone': '',
          'whatsapp': null,
          'email': ' ',
          'faqs': <dynamic>[],
        },
      }, languageCode: 'ar');

      expect(info.phone, isNull);
      expect(info.whatsapp, isNull);
      expect(info.email, isNull);
      expect(info.faqs, isEmpty);
      expect(info.hasContact, isFalse);
      expect(info.isEmpty, isTrue);
    });

    test('localized labels resolve to the UI language', () {
      final SupportInfo info = SupportInfoModel.fromJson(<String, dynamic>{
        'address': <String, dynamic>{'ar': 'الرياض', 'en': 'Riyadh'},
        'faqs': <dynamic>[
          <String, dynamic>{
            'q': <String, dynamic>{'ar': 'سؤال', 'en': 'Question'},
            'a': <String, dynamic>{'ar': 'جواب', 'en': 'Answer'},
          },
        ],
      }, languageCode: 'ar');

      expect(info.address, 'الرياض');
      expect(
        info.faqs.single,
        const SupportFaq(question: 'سؤال', answer: 'جواب'),
      );
    });

    test('faqs sent JSON-encoded, with unusable items skipped', () {
      final SupportInfo info = SupportInfoModel.fromJson(<String, dynamic>{
        'faqs':
            '[{"question":"Q1","answer":"A1"},{"question":"no answer"},"junk"]',
      }, languageCode: 'en');

      expect(info.faqs, const <SupportFaq>[
        SupportFaq(question: 'Q1', answer: 'A1'),
      ]);
    });

    test('working_hours as a list or a day map becomes lines', () {
      expect(
        SupportInfoModel.fromJson(<String, dynamic>{
          'working_hours': <dynamic>['Sat–Thu 9–23', 'Fri 14–23'],
        }, languageCode: 'en').workingHours,
        'Sat–Thu 9–23\nFri 14–23',
      );
      expect(
        SupportInfoModel.fromJson(<String, dynamic>{
          'working_hours': <String, dynamic>{'Sat': '9–23', 'Fri': '14–23'},
        }, languageCode: 'en').workingHours,
        'Sat: 9–23\nFri: 14–23',
      );
    });

    test('throws ServerException when the body is not an object', () {
      expect(
        () => SupportInfoModel.fromJson(<dynamic>[], languageCode: 'en'),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('SupportRepositoryImpl', () {
    test('GETs the public support-info endpoint', () async {
      final FakeDioConsumer consumer = FakeDioConsumer(
        response: <String, dynamic>{'phone': '920000000', 'faqs': <dynamic>[]},
      );

      final Either<Failure, SupportInfo> result = await SupportRepositoryImpl(
        remote: SupportRemoteDataSourceImpl(
          consumer: consumer,
          languageCode: () => 'en',
        ),
      ).getSupportInfo();

      expect(consumer.lastVerb, 'GET');
      expect(consumer.lastPath, ApiEndpoints.supportInfo);
      expect(consumer.lastPath, '/api/v1/customer/support-info');
      expect(
        result,
        const Right<Failure, SupportInfo>(SupportInfo(phone: '920000000')),
      );
    });

    test('a network error maps to a failure, not a throw', () async {
      final FakeDioConsumer consumer = FakeDioConsumer()
        ..error = const InternetConnectionException();

      final Either<Failure, SupportInfo> result = await SupportRepositoryImpl(
        remote: SupportRemoteDataSourceImpl(
          consumer: consumer,
          languageCode: () => 'en',
        ),
      ).getSupportInfo();

      expect(result.isLeft(), isTrue);
    });
  });
}
