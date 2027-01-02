/// The links the payment page may move between.
abstract final class PaymentLinks {
  /// Where the server sends the customer once Moyasar is done. Caught
  /// inside the app's own web view, so the scheme isn't registered with the
  /// OS — no other app can open it or listen for it.
  static const String callback = 'ssmapp://payment';

  static final Uri _callback = Uri.parse(callback);

  /// Whether [url] is the way back. Its `status` is deliberately not read:
  /// anything can build that link, so only the server's answer counts.
  static bool isCallback(String? url) {
    final Uri? uri = url == null ? null : Uri.tryParse(url);
    return uri != null &&
        uri.scheme == _callback.scheme &&
        uri.host == _callback.host;
  }

  /// What may load in the payment page: secure pages (Moyasar, the bank's
  /// 3-D Secure), and the inline documents their frames use.
  static bool isAllowed(String url) =>
      switch (Uri.tryParse(url)?.scheme.toLowerCase()) {
        'https' || 'about' || 'data' || 'blob' => true,
        _ => false,
      };

  /// Never handed to the system: insecure pages, scripts, local files, and
  /// texting on the customer's behalf.
  static const Set<String> _neverOpened = <String>{
    '',
    'http',
    'javascript',
    'file',
    'content',
    'filesystem',
    'view-source',
    'sms',
    'smsto',
  };

  /// A link to another app — a bank's, to approve the payment in. `app` is
  /// what to ask the system to open; `web` the secure page to show instead
  /// without that app. Both null for anything that isn't one.
  ///
  /// Android's `intent:` links are only read for the link they wrap: the
  /// page never chooses which component of an app gets opened.
  static ({Uri? app, Uri? web}) appLink(String? url) {
    final Uri? uri = url == null ? null : Uri.tryParse(url);
    if (url == null || uri == null || isAllowed(url)) {
      return (app: null, web: null);
    }
    if (!uri.isScheme('intent')) return (app: _openable(uri), web: null);

    final int extras = url.indexOf('#Intent;');
    if (extras < 0) return (app: null, web: null);
    final Map<String, String> fields = <String, String>{
      for (final String field in url.substring(extras).split(';'))
        if (field.indexOf('=') case final int i when i > 0)
          field.substring(0, i): field.substring(i + 1),
    };
    final String? scheme = fields['scheme'];
    final Uri? wrapped = scheme == null
        ? null
        : Uri.tryParse('$scheme${url.substring('intent'.length, extras)}');
    final bool wrapsPage = wrapped?.isScheme('https') ?? false;
    return (
      app: wrapped == null || wrapsPage ? null : _openable(wrapped),
      web: wrapsPage
          ? wrapped
          : _securePage(fields['S.browser_fallback_url']),
    );
  }

  static Uri? _openable(Uri uri) =>
      _neverOpened.contains(uri.scheme) ||
          uri.scheme == 'intent' ||
          uri.scheme == _callback.scheme ||
          isAllowed('$uri')
      ? null
      : uri;

  static Uri? _securePage(String? encoded) {
    if (encoded == null) return null;
    try {
      final Uri page = Uri.parse(Uri.decodeComponent(encoded));
      return page.isScheme('https') ? page : null;
    } on ArgumentError {
      return null;
    } on FormatException {
      return null;
    }
  }
}
