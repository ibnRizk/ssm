import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/theme/app_dimens.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../../../../core/widgets/error_text.dart';
import '../../domain/payment_links.dart';

/// Moyasar's hosted page. The card is typed there, never in the app: no
/// script is injected and no channel is opened into the page.
///
/// Stateful to own the controller and the local loading / failed flags.
class PaymentWebView extends StatefulWidget {
  final Uri url;

  /// The page reached [PaymentLinks.callback]. Called once.
  final VoidCallback onReturned;

  /// The page itself couldn't load; it offers a reload by itself.
  final VoidCallback onLoadFailed;

  /// Opens another app (a bank's); false when it couldn't. Swapped in tests.
  final Future<bool> Function(Uri link) openApp;

  const PaymentWebView({
    super.key,
    required this.url,
    required this.onReturned,
    required this.onLoadFailed,
    this.openApp = _launch,
  });

  static Future<bool> _launch(Uri link) async {
    try {
      return await launchUrl(link, mode: LaunchMode.externalApplication);
    } on PlatformException {
      return false;
    }
  }

  @override
  State<PaymentWebView> createState() => _PaymentWebViewState();
}

class _PaymentWebViewState extends State<PaymentWebView> {
  /// WebKit's "frame load interrupted" and "cancelled" — what blocking a
  /// navigation, or a newer one, is reported as.
  static const Set<int> _interrupted = <int>{102, -999};

  late final WebViewController _controller;
  int _progress = 0;
  bool _failed = false;
  bool _returned = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      // The gateway and the bank's 3-D Secure page need scripts.
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: _onNavigation,
          onPageStarted: _checkReturn,
          onUrlChange: (UrlChange change) => _checkReturn(change.url),
          onProgress: (int progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onWebResourceError: _onError,
          onSslAuthError: (SslAuthError error) {
            error.cancel();
            _fail();
          },
        ),
      )
      // Without these, iOS answers a bank page's "are you sure?" with "no"
      // without ever showing it.
      ..setOnJavaScriptAlertDialog(
        (JavaScriptAlertDialogRequest request) =>
            _ask(request.message, canRefuse: false),
      )
      ..setOnJavaScriptConfirmDialog(
        (JavaScriptConfirmDialogRequest request) =>
            _ask(request.message, canRefuse: true),
      )
      ..loadRequest(widget.url);
  }

  NavigationDecision _onNavigation(NavigationRequest request) {
    if (_checkReturn(request.url)) return NavigationDecision.prevent;
    if (PaymentLinks.isAllowed(request.url)) return NavigationDecision.navigate;
    unawaited(_openAppLink(request.url));
    return NavigationDecision.prevent;
  }

  /// The bank's app, or its web page without it. The payment screen checks
  /// the payment when the customer comes back.
  Future<void> _openAppLink(String? url) async {
    final (:Uri? app, :Uri? web) = PaymentLinks.appLink(url);
    if (app == null && web == null) return;
    if (app != null && await widget.openApp(app)) return;
    if (!mounted || _returned) return;
    if (web != null) {
      await _controller.loadRequest(web);
    } else {
      showAppSnackBar(
        context: context,
        message: Strings.paymentAppNotOpened,
        type: ToastType.error,
      );
    }
  }

  Future<bool> _ask(String message, {required bool canRefuse}) async {
    if (!mounted) return false;
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (BuildContext context) => AlertDialog(
            content: Text(message),
            actions: <Widget>[
              if (canRefuse)
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(Strings.cancel),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(Strings.ok),
              ),
            ],
          ),
        ) ??
        false;
  }

  bool _checkReturn(String? url) {
    if (!PaymentLinks.isCallback(url)) return false;
    if (!_returned && mounted) {
      _returned = true;
      widget.onReturned();
    }
    return true;
  }

  void _onError(WebResourceError error) {
    // Android may skip the navigation request for a redirect and report the
    // unknown scheme here instead — that's still the way back.
    if (_checkReturn(error.url)) return;
    if (error.isForMainFrame == false ||
        _interrupted.contains(error.errorCode)) {
      return;
    }
    // Likewise for a bank's link; the page is gone by then, so it's offered
    // again from the start for when the customer comes back.
    if (PaymentLinks.appLink(error.url).app case final Uri app) {
      unawaited(widget.openApp(app));
    }
    _fail();
  }

  void _fail() {
    if (_returned || !mounted) return;
    setState(() => _failed = true);
    widget.onLoadFailed();
  }

  /// From the start of the invoice, not a reload: that could send the last
  /// form again. A paid invoice just shows as paid.
  void _retry() {
    setState(() {
      _failed = false;
      _progress = 0;
    });
    _controller.loadRequest(widget.url);
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return Center(
        child: ErrorText(
          message: Strings.paymentPageFailed,
          margin: EdgeInsets.all(AppSpacing.screen.w),
          onRetry: _retry,
        ),
      );
    }
    return Column(
      children: <Widget>[
        SizedBox(
          height: 3.h,
          child: _progress < 100
              ? LinearProgressIndicator(value: _progress / 100)
              : null,
        ),
        Expanded(child: WebViewWidget(controller: _controller)),
      ],
    );
  }
}
