import 'package:flutter/material.dart';
import 'package:moyasar/moyasar.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/navigation/safe_overlay_pop.dart';
import '../../widgets/app_page_close_button.dart';

class Moyasar3dsResult {
  const Moyasar3dsResult({
    required this.status,
    this.paymentId = '',
  });

  final String status;
  final String paymentId;
}

class Moyasar3dsScreen extends StatefulWidget {
  const Moyasar3dsScreen({
    super.key,
    required this.url,
    required this.isAr,
  });

  final Uri url;
  final bool isAr;

  @override
  State<Moyasar3dsScreen> createState() => _Moyasar3dsScreenState();
}

class _Moyasar3dsScreenState extends State<Moyasar3dsScreen> {
  late final WebViewController _controller;
  bool _loading = true;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == false) return;
            if (mounted) {
              setState(() {
                _loading = false;
                _loadFailed = true;
              });
            }
          },
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null) return NavigationDecision.prevent;
            if (_isCallback(uri)) {
              Navigator.of(context).pop(_resultFromUri(uri));
              return NavigationDecision.prevent;
            }
            if (uri.scheme == 'https' || uri.scheme == 'http') {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
        ),
      )
      ..loadRequest(widget.url);
  }

  bool _isCallback(Uri uri) {
    final callback = Uri.tryParse(PaymentConfig.callbackUrl);
    if (callback == null) return false;
    return uri.scheme == callback.scheme &&
        uri.host == callback.host &&
        uri.port == callback.port &&
        _normalizedPath(uri.path) == _normalizedPath(callback.path);
  }

  String _normalizedPath(String path) {
    if (path.length > 1 && path.endsWith('/')) {
      return path.substring(0, path.length - 1);
    }
    return path;
  }

  Moyasar3dsResult _resultFromUri(Uri uri) {
    final query = uri.queryParameters;
    return Moyasar3dsResult(
      status: (query['status'] ?? query['moyasar_status'] ?? 'return')
          .trim()
          .toLowerCase(),
      paymentId:
          (query['id'] ?? query['payment_id'] ?? query['moyasar_payment'] ?? '')
              .trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: AppPageCloseButton(
          isArabic: widget.isAr,
          onPressed: () => SafeOverlayPop.pop(context),
        ),
        title: Text(widget.isAr
            ? 'التحقق الآمن من الدفع'
            : 'Secure payment verification'),
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading)
            const Align(
              alignment: Alignment.topCenter,
              child: LinearProgressIndicator(),
            ),
          if (_loadFailed)
            ColoredBox(
              color:
                  Theme.of(context).colorScheme.surface.withValues(alpha: 0.96),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.isAr
                            ? 'تعذّر تحميل صفحة التحقق. يمكنك إعادة المحاولة أو العودة للدفع.'
                            : 'The verification page could not be loaded. Retry or return to checkout.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () {
                          setState(() {
                            _loadFailed = false;
                            _loading = true;
                          });
                          _controller.loadRequest(widget.url);
                        },
                        icon: const Icon(Icons.refresh),
                        label: Text(widget.isAr ? 'إعادة المحاولة' : 'Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
