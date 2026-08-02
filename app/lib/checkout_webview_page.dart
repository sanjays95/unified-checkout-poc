// webview_flutter gives us WebViewController (drives the embedded browser)
// and WebViewWidget (the actual widget that paints it on screen).
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
// Android-only extras that plain webview_flutter doesn't expose — this is
// where `setPaymentRequestEnabled` (needed for Google Pay) lives.
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'dart:convert';

import 'config.dart';

/// Hosts `checkout.html` (served by our Node backend) inside a Flutter
/// WebView. `checkout.html` is where the actual Cybersource Unified
/// Checkout JS SDK runs — this page's job is just to load it, hand it the
/// amount/currency, and listen for the "done" message it posts back via the
/// `FlutterChannel` JavaScript channel (see checkout.html's `notifyFlutter`).
class CheckoutWebViewPage extends StatefulWidget {
  final String amount;
  final String currency;

  const CheckoutWebViewPage({
    super.key,
    required this.amount,
    required this.currency,
  });

  @override
  State<CheckoutWebViewPage> createState() => _CheckoutWebViewPageState();
}

class _CheckoutWebViewPageState extends State<CheckoutWebViewPage> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();

    _controller = WebViewController()
      // Unified Checkout's JS SDK needs JavaScript enabled — WebViews block
      // it by default.
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      // This registers `window.FlutterChannel` inside the page's JS
      // context. Whatever checkout.html passes to
      // `FlutterChannel.postMessage(...)` arrives here as a plain string
      // (JSON-encoded — see `notifyFlutter` in checkout.html).
      ..addJavaScriptChannel(
        'FlutterChannel',
        onMessageReceived: _handleMessageFromWebView,
      )
      // NavigationDelegate reports page-load lifecycle events for whatever
      // URL the WebView is currently showing. We only use it for logging
      // here, but this is also where you'd intercept/cancel navigation if
      // you ever needed to (e.g. block a URL).
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) => _log('Page loading: $url'),
          onPageFinished: (url) => _log('Page finished loading: $url'),
          onWebResourceError: (error) =>
              _log('WebView error: ${error.description} (${error.errorCode})'),
        ),
      );

    // initState() can't be `async`, so the actual user-agent lookup + page
    // load happens in this separate async method, fired-and-forgotten here.
    _configureAndLoad();
  }

  // debugPrint is Flutter's equivalent of Android's Log.d — it shows up in
  // the `flutter run` terminal and in `adb logcat` (unlike plain `print`,
  // it won't get silently truncated/dropped on Android for longer lines).
  void _log(String message) {
    debugPrint('[CheckoutWebView] $message');
  }

  Future<void> _configureAndLoad() async {
    _log('Amount: ${widget.amount} ${widget.currency}');

    // Google requires this exact suffix on the WebView's user agent before
    // it will allow the Payment Request API (Google Pay) to run inside an
    // Android WebView at all — see:
    // https://developers.google.com/pay/api/android/guides/recipes/using-android-webview
    // We read the real default UA first and append to it, rather than
    // replacing it outright, so we don't accidentally break how Cybersource's
    // SDK (or ngrok) detects the browser from the UA string.
    final defaultUserAgent = await _controller.getUserAgent();
    _log('Default user agent: $defaultUserAgent');
    if (defaultUserAgent != null) {
      final newUserAgent = '$defaultUserAgent GOOGLE_PAY_SUPPORTED';
      await _controller.setUserAgent(newUserAgent);
      _log('User agent set to: $newUserAgent');
    }

    // The Payment Request API (what Google Pay needs) is normally disabled
    // inside an embedded Android WebView. `_controller.platform` is the
    // generic WebViewController's escape hatch down to the Android-specific
    // implementation, which is the only place this toggle exists — plain
    // webview_flutter doesn't know about it. iOS has no such restriction, so
    // this whole block is Android-only.
    final platformController = _controller.platform;
    if (platformController is AndroidWebViewController) {
      final supported = await platformController.isWebViewFeatureSupported(
        WebViewFeatureType.paymentRequest,
      );
      _log('Google Pay WebView feature supported: $supported');
      if (supported) {
        await platformController.setPaymentRequestEnabled(true);
        _log('Payment Request API enabled on this WebView.');
      } else {
        _log('Payment Request API NOT enabled (unsupported on this device).');
      }
    } else {
      _log('Not running on Android — Payment Request setup skipped.');
    }

    // Build the URL to our checkout page, passing amount/currency as query
    // params (checkout.html reads them via URLSearchParams).
    final uri = Uri.parse('$kBaseUrl/checkout.html').replace(
      queryParameters: {
        'amount': widget.amount,
        'currency': widget.currency,
      },
    );

    await _controller.loadRequest(
      uri,
      // Only needed while kBaseUrl points at a free ngrok tunnel: ngrok
      // shows an interstitial "you're about to visit..." warning page to
      // anything that looks like a real browser, which would replace
      // checkout.html entirely. This header tells ngrok to skip it. Once
      // you're on a real domain (or a paid ngrok plan), this header is
      // harmless but unnecessary.
      headers: const {'ngrok-skip-browser-warning': 'true'},
    );
  }

  void _handleMessageFromWebView(JavaScriptMessage message) {
    if (!mounted) return;

    _log('From WebView: ${message.message}');

    Map<String, dynamic> payload;
    try {
      payload = jsonDecode(message.message) as Map<String, dynamic>;
    } catch (_) {
      // Not JSON we understand — ignore rather than crash the app.
      return;
    }

    final status = payload['status'];

    if (status == 'success') {
      // Pop back to HomePage, handing the result along in case the caller
      // wants to show it (see `Navigator.pop` return value convention).
      Navigator.of(context).pop(payload);
    } else if (status == 'error') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Checkout error: ${payload['message']}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Unified Checkout')),
      // WebViewWidget is the actual "browser surface" widget; it just
      // renders whatever page `_controller` has loaded.
      body: WebViewWidget(controller: _controller),
    );
  }
}
