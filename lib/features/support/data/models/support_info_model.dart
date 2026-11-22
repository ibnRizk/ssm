import '../../../../core/api/json_readers.dart';
import '../../../../core/error/exceptions.dart';
import '../../domain/entities/support_info.dart';

/// `GET /customer/support-info` → `{ business_name, phone, whatsapp, email,
/// address, working_hours, faqs: [] }`, at the top level or under `data`.
/// Read leniently: `working_hours` may be a string, a list or a day→hours
/// map; `faqs` may arrive JSON-encoded, and its items use
/// `question`/`answer` (or `q`/`a`, `title`/`body`), each a string or an
/// `{ar, en}` map.
abstract final class SupportInfoModel {
  /// Throws [ServerException] when the body isn't an object.
  static SupportInfo fromJson(dynamic json, {required String languageCode}) {
    final dynamic body = json is Map && json['data'] is Map
        ? json['data']
        : json;
    if (body is! Map) throw const ServerException();
    String? text(dynamic value) =>
        jsonLocalizedText(value)?.resolve(languageCode);
    return SupportInfo(
      businessName: text(body['business_name']),
      phone: jsonString(body['phone']),
      whatsapp: jsonString(body['whatsapp']),
      email: jsonString(body['email']),
      address: text(body['address']),
      workingHours: _workingHours(body['working_hours'], text),
      faqs: _faqs(jsonDecodedIfString(body['faqs']), text),
    );
  }

  static String? _workingHours(dynamic value, String? Function(dynamic) text) {
    final List<String> lines = switch (value) {
      final List<dynamic> list => list.map(text).nonNulls.toList(),
      // A day → hours map; an `{ar, en}` map is one translated value.
      final Map<dynamic, dynamic> map when !_isLanguageMap(map) => <String>[
        for (final MapEntry<dynamic, dynamic> e in map.entries)
          if (text(e.value) case final String hours) '${e.key}: $hours',
      ],
      _ => <String>[?text(value)],
    };
    return lines.isEmpty ? null : lines.join('\n');
  }

  static bool _isLanguageMap(Map<dynamic, dynamic> map) =>
      map.isNotEmpty &&
      map.keys.every(
        (dynamic k) => const <String>{'ar', 'en'}.contains('$k'.toLowerCase()),
      );

  static List<SupportFaq> _faqs(dynamic value, String? Function(dynamic) text) {
    if (value is! List) return const <SupportFaq>[];
    return value
        .map((dynamic item) {
          if (item is! Map) return null;
          final String? question = text(
            item['question'] ?? item['q'] ?? item['title'],
          );
          final String? answer = text(
            item['answer'] ?? item['a'] ?? item['body'],
          );
          return question == null || answer == null
              ? null
              : SupportFaq(question: question, answer: answer);
        })
        .whereType<SupportFaq>()
        .toList(growable: false);
  }
}
