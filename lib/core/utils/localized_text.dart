import 'package:equatable/equatable.dart';

/// A label the server sends either already translated (a plain string, in
/// the `X-localization` language of the request) or in every language at
/// once (`{ "ar": "…", "en": "…" }`, as realtime events do).
///
/// Pure Dart, so domain entities can carry it. Resolve it for the UI with
/// [resolve], or `LocalizedTextCurrent.current` in presentation code.
class LocalizedText extends Equatable {
  /// The single already-translated value, when the server sent a string.
  final String? text;

  /// Language code → value, when the server sent a map.
  final Map<String, String> translations;

  const LocalizedText.plain(String this.text)
    : translations = const <String, String>{};

  const LocalizedText.translated(this.translations) : text = null;

  /// [languageCode]'s value; else the plain value; else Arabic (the app's
  /// default), English, or whatever language there is.
  String resolve(String languageCode) =>
      translations[languageCode] ??
      text ??
      translations['ar'] ??
      translations['en'] ??
      translations.values.first;

  @override
  List<Object?> get props => [text, translations];
}
