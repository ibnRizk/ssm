import '../../config/locale/app_localizations.dart';
import '../../injection_container.dart';
import 'localized_text.dart';

/// The app's current UI language — the one `Strings` are rendered in.
/// Arabic (the app's default) before the localizations are loaded.
String get currentLanguageCode =>
    ServiceLocator.instance.isRegistered<AppLocalizations>()
    ? appLocalizations.locale?.languageCode ?? 'ar'
    : 'ar';

extension LocalizedTextCurrent on LocalizedText {
  /// This label in [currentLanguageCode].
  String get current => resolve(currentLanguageCode);
}
