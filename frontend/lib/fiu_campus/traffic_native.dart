import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

class TrafficFrame extends StatefulWidget {
  const TrafficFrame({required this.uri, super.key});
  final Uri uri;
  @override
  State<TrafficFrame> createState() => _TrafficFrameState();
}

class _TrafficFrameState extends State<TrafficFrame> {
  WebViewController? controller;
  Timer? deadline;
  bool loading = true;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    deadline = Timer(const Duration(seconds: 25), _fail);
    unawaited(_start());
  }

  void _fail() {
    deadline?.cancel();
    if (mounted && !failed) setState(() => failed = true);
  }

  Future<void> _start() async {
    try {
      if (!widget.uri.originSafeForTraffic) {
        _fail();
        return;
      }
      final view = WebViewController();
      await view.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final target = Uri.tryParse(request.url);
            if (request.url == 'about:blank' ||
                (target != null && target.originSafeForTraffic)) {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true) _fail();
          },
          onPageFinished: (url) {
            if (!mounted || failed || url == 'about:blank') return;
            deadline?.cancel();
            setState(() => loading = false);
          },
        ),
      );
      await view.setJavaScriptMode(JavaScriptMode.unrestricted);
      if (!mounted || failed) return;
      setState(() => controller = view);
      await view.loadRequest(widget.uri);
    } catch (_) {
      _fail();
    }
  }

  @override
  void dispose() {
    deadline?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (failed) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Traffic map unavailable. Check your connection and tap Reload traffic map.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        if (controller != null) WebViewWidget(controller: controller!),
        if (loading)
          const Align(
            alignment: Alignment.topCenter,
            child: LinearProgressIndicator(),
          ),
      ],
    );
  }
}

extension on Uri {
  bool get originSafeForTraffic =>
      scheme == 'https' &&
      host == 'embed.waze.com' &&
      port == 443 &&
      userInfo.isEmpty &&
      path == '/iframe';
}
