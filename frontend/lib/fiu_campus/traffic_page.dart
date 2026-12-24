import 'package:material_ui/material_ui.dart';
import 'traffic_native.dart' if (dart.library.js_interop) 'traffic_web.dart';

/// Fixed public locations. Never pass a route, account ID or position to Waze.
Uri fiuTrafficUri({required bool wider}) =>
    Uri.https('embed.waze.com', '/iframe', {
      // Separate centres so a wide map never marks a different point as FIU.
      'zoom': wider ? '12' : '15',
      'lat': wider ? '35.333' : '35.329921',
      'lon': wider ? '33.338' : '33.361406',
      if (!wider) 'pin': '1',
    });

class FiuTrafficPage extends StatefulWidget {
  const FiuTrafficPage({super.key, this.mapBuilder});
  final Widget Function(Uri uri)? mapBuilder;
  @override
  State<FiuTrafficPage> createState() => _FiuTrafficPageState();
}

class _FiuTrafficPageState extends State<FiuTrafficPage> {
  bool wider = false;
  int revision = 0;
  @override
  Widget build(BuildContext context) {
    final uri = fiuTrafficUri(wider: wider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Traffic near FIU'),
        actions: [
          IconButton(
            key: const ValueKey('trafficReload'),
            tooltip: 'Reload traffic map',
            onPressed: () => setState(() => revision++),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxHeight < 360;
            return Column(
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: constraints.maxHeight * .4,
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Column(
                      children: [
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 10,
                          children: [
                            for (final area in const [false, true])
                              ChoiceChip(
                                label: Text(area ? 'Girne area' : 'FIU campus'),
                                selected: wider == area,
                                onSelected: (_) => setState(() {
                                  wider = area;
                                  revision++;
                                }),
                              ),
                          ],
                        ),
                        Text(
                          compact
                              ? 'Road traffic only. Coverage varies.'
                              : 'Traffic reports may be incomplete. Walking routes stay unchanged.',
                          style: Theme.of(context).textTheme.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 4),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: KeyedSubtree(
                    key: ValueKey('traffic-map-$revision'),
                    child:
                        widget.mapBuilder?.call(uri) ??
                        TrafficFrame(key: ValueKey(uri.toString()), uri: uri),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
