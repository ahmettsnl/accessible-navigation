import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

class TrafficFrame extends StatelessWidget {
  const TrafficFrame({required this.uri, super.key});
  final Uri uri;

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(
    tagName: 'iframe',
    onElementCreated: (Object element) {
      final frame = element as web.HTMLIFrameElement;
      frame
        ..title = (uri.queryParameters['pin'] == '1'
            ? 'Road traffic near FIU'
            : 'Road traffic around Girne')
        ..setAttribute('referrerpolicy', 'no-referrer')
        ..setAttribute(
          'allow',
          "geolocation 'none'; camera 'none'; microphone 'none'",
        )
        ..setAttribute(
          'style',
          'border:0;width:100%;height:100%;display:block;',
        )
        ..src = uri.toString();
    },
  );
}
