import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/theme/app_theme.dart';
import 'package:ssm/core/utils/values/strings.dart';
import 'package:ssm/features/payments/presentation/widgets/payment_web_view.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import '../../helpers/payment_app.dart';

/// Stands in for the native web view: records what the app asks of it and
/// lets a test raise what the native side would.
class _FakePlatform extends WebViewPlatform {
  final List<Uri> loaded = <Uri>[];
  late _FakeDelegate delegate;
  late Future<void> Function(JavaScriptAlertDialogRequest) alert;
  late Future<bool> Function(JavaScriptConfirmDialogRequest) confirm;

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) => delegate = _FakeDelegate(params);

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) => _FakeController(params, this);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) => _FakeWidget(params);
}

class _FakeDelegate extends PlatformNavigationDelegate {
  late NavigationRequestCallback onRequest;
  late PageEventCallback onStarted;
  late WebResourceErrorCallback onError;
  late UrlChangeCallback onUrl;
  late SslAuthErrorCallback onSsl;

  _FakeDelegate(super.params) : super.implementation();

  Future<NavigationDecision> go(String url) async => onRequest(
    NavigationRequest(url: url, isMainFrame: true),
  );

  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback f) async =>
      onRequest = f;

  @override
  Future<void> setOnPageStarted(PageEventCallback f) async => onStarted = f;

  @override
  Future<void> setOnPageFinished(PageEventCallback f) async {}

  @override
  Future<void> setOnProgress(ProgressCallback f) async {}

  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback f) async =>
      onError = f;

  @override
  Future<void> setOnUrlChange(UrlChangeCallback f) async => onUrl = f;

  @override
  Future<void> setOnSSlAuthError(SslAuthErrorCallback f) async => onSsl = f;
}

class _FakeController extends PlatformWebViewController {
  final _FakePlatform platform;

  _FakeController(super.params, this.platform) : super.implementation();

  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {}

  @override
  Future<void> setOnJavaScriptAlertDialog(
    Future<void> Function(JavaScriptAlertDialogRequest request) f,
  ) async => platform.alert = f;

  @override
  Future<void> setOnJavaScriptConfirmDialog(
    Future<bool> Function(JavaScriptConfirmDialogRequest request) f,
  ) async => platform.confirm = f;

  @override
  Future<void> loadRequest(LoadRequestParams params) async =>
      platform.loaded.add(params.uri);
}

class _FakeWidget extends PlatformWebViewWidget {
  _FakeWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const Text('page');
}

class _FakeSslError extends PlatformSslAuthError {
  int cancelled = 0;
  int proceeded = 0;

  _FakeSslError() : super(certificate: null, description: 'expired');

  @override
  Future<void> cancel() async => cancelled++;

  @override
  Future<void> proceed() async => proceeded++;
}

final Uri _url = Uri.parse('https://checkout.moyasar.com/pay-1');
const String _callback = 'ssmapp://payment?status=paid&payment_id=pay-1';

WebResourceError _error({bool? mainFrame = true, String? url, int code = -2}) =>
    WebResourceError(
      errorCode: code,
      description: 'net::ERR',
      isForMainFrame: mainFrame,
      url: url,
    );

void main() {
  installScreenDependencies();

  late _FakePlatform platform;
  late int returned;
  late int failed;
  late List<Uri> opened;
  late bool appInstalled;

  setUp(() {
    opened = <Uri>[];
    appInstalled = true;
    platform = _FakePlatform();
    WebViewPlatform.instance = platform;
    returned = 0;
    failed = 0;
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          theme: appTheme,
          home: Scaffold(
            body: PaymentWebView(
              url: _url,
              onReturned: () => returned++,
              onLoadFailed: () => failed++,
              openApp: (Uri link) async {
                opened.add(link);
                return appInstalled;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('loads the link', (WidgetTester tester) async {
    await open(tester);

    expect(platform.loaded, <Uri>[_url]);
  });

  testWidgets('the bank page may open; an insecure one may not', (
    WidgetTester tester,
  ) async {
    await open(tester);

    expect(
      await platform.delegate.go('https://acs.bank.example/3ds'),
      NavigationDecision.navigate,
    );
    expect(
      await platform.delegate.go('http://acs.bank.example/3ds'),
      NavigationDecision.prevent,
    );
  });

  group("a link to the bank's app", () {
    const String intent =
        'intent://approve#Intent;scheme=mybank;'
        'S.browser_fallback_url=https%3A%2F%2Fbank.example%2Fweb;end';

    testWidgets('opens it, leaving the page as it is', (
      WidgetTester tester,
    ) async {
      await open(tester);

      final NavigationDecision decision = await platform.delegate.go(intent);
      await tester.pump();

      expect(decision, NavigationDecision.prevent);
      expect(opened, <Uri>[Uri.parse('mybank://approve')]);
      expect(platform.loaded, <Uri>[_url]);
    });

    testWidgets('without the app, shows its web page', (
      WidgetTester tester,
    ) async {
      appInstalled = false;
      await open(tester);

      await platform.delegate.go(intent);
      await tester.pump();

      expect(platform.loaded.last, Uri.parse('https://bank.example/web'));
    });

    testWidgets('with neither, says so', (WidgetTester tester) async {
      appInstalled = false;
      await open(tester);

      await platform.delegate.go('mybank://approve');
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text(Strings.paymentAppNotOpened), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('reported only as an error, it still opens', (
      WidgetTester tester,
    ) async {
      await open(tester);

      platform.delegate.onError(_error(url: 'mybank://approve', code: -10));
      await tester.pump();

      expect(opened, <Uri>[Uri.parse('mybank://approve')]);
      expect(find.text(Strings.paymentPageFailed), findsOneWidget);
    });

    testWidgets('the way back is never handed to another app', (
      WidgetTester tester,
    ) async {
      await open(tester);

      await platform.delegate.go(_callback);
      await tester.pump();

      expect(opened, isEmpty);
    });
  });

  group("the bank page's question", () {
    for (final (String label, bool answer) in <(String, bool)>[
      ('OK', true),
      ('Cancel', false),
    ]) {
      testWidgets('is shown, and "$label" is the answer', (
        WidgetTester tester,
      ) async {
        await open(tester);
        final Future<bool> asked = platform.confirm(
          const JavaScriptConfirmDialogRequest(message: 'Sure?', url: ''),
        );
        await tester.pumpAndSettle();
        expect(find.text('Sure?'), findsOneWidget);

        await tester.tap(find.text(label));
        await tester.pumpAndSettle();

        expect(await asked, answer);
      });
    }

    testWidgets('a message only has OK', (WidgetTester tester) async {
      await open(tester);
      final Future<void> shown = platform.alert(
        const JavaScriptAlertDialogRequest(message: 'Declined', url: ''),
      );
      await tester.pumpAndSettle();
      expect(find.text('Cancel'), findsNothing);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await shown;
      expect(find.text('Declined'), findsNothing);
    });
  });

  testWidgets('the way back closes the page, once, however it arrives', (
    WidgetTester tester,
  ) async {
    await open(tester);

    expect(await platform.delegate.go(_callback), NavigationDecision.prevent);
    platform.delegate.onStarted(_callback);
    platform.delegate.onUrl(const UrlChange(url: _callback));
    platform.delegate.onError(_error(url: _callback));

    expect(returned, 1);
    expect(failed, 0);
  });

  testWidgets('Android reporting it only as an unknown-scheme error is the '
      'way back too', (WidgetTester tester) async {
    await open(tester);

    platform.delegate.onError(_error(url: _callback, code: -10));
    await tester.pump();

    expect(returned, 1);
    expect(find.text(Strings.paymentPageFailed), findsNothing);
  });

  testWidgets('a page that cannot load offers it again from the start', (
    WidgetTester tester,
  ) async {
    await open(tester);
    platform.delegate.onError(_error(url: '$_url'));
    await tester.pump();
    expect(find.text(Strings.paymentPageFailed), findsOneWidget);
    expect(failed, 1);

    await tester.tap(find.byType(ElevatedButton).first);
    await tester.pump();

    expect(platform.loaded, <Uri>[_url, _url]);
    expect(find.text('page'), findsOneWidget);
  });

  testWidgets('a broken picture, or a blocked navigation, is not that', (
    WidgetTester tester,
  ) async {
    await open(tester);

    platform.delegate.onError(_error(mainFrame: false));
    platform.delegate.onError(_error(code: 102));
    platform.delegate.onError(_error(code: -999));
    await tester.pump();

    expect(find.text('page'), findsOneWidget);
    expect(failed, 0);
  });

  testWidgets('a bad certificate is refused, never accepted', (
    WidgetTester tester,
  ) async {
    await open(tester);
    final _FakeSslError error = _FakeSslError();

    platform.delegate.onSsl(error);
    await tester.pump();

    expect((error.cancelled, error.proceeded), (1, 0));
    expect(find.text(Strings.paymentPageFailed), findsOneWidget);
  });
}
