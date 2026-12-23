import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'mobility_check.dart';
import 'survey_data.dart' as data;

/// Display local snapshots only. No survey point can become a route endpoint.
class SurveyPage extends StatefulWidget {
  const SurveyPage({super.key, this.showTiles = true});
  final bool showTiles;
  @override
  State<SurveyPage> createState() => _SurveyPageState();
}

class _SurveyPageState extends State<SurveyPage> {
  static const ink = Color(0xff103440);
  static const teal = Color(0xff006b61);
  static const amber = Color(0xff995506);
  static const red = Color(0xffac3540);
  static const blue = Color(0xff324fbe);
  bool girne = false;
  bool services = true;
  bool alternative = true;
  int revision = 0;
  bool campusFocus = false;

  void frame({bool campus = false}) {
    setState(() {
      campusFocus = campus;
      revision++;
    });
  }

  Widget legend(Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 18, height: 5, color: color),
      const SizedBox(width: 7),
      Flexible(child: Text(label, style: const TextStyle(fontSize: 13))),
    ],
  );

  Widget pin(String label, Color color) => Center(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Text(
        label,
        textScaler: TextScaler.noScaling,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
  );

  Widget map() {
    final lines = campusFocus ? data.pilotLines : data.extended;
    final fit = girne
        ? [...data.steps, ...data.detour]
        : [for (final line in lines) ...line];
    return Stack(
      fit: StackFit.expand,
      children: [
        FlutterMap(
          key: ValueKey('survey-map-$girne-$revision'),
          options: MapOptions(
            initialCameraFit: CameraFit.bounds(
              bounds: LatLngBounds.fromPoints(fit),
              padding: girne
                  ? const EdgeInsets.fromLTRB(48, 60, 48, 40)
                  : const EdgeInsets.all(36),
              maxZoom: girne ? 21.0 : 20.0,
            ),
            maxZoom: 21,
          ),
          children: [
            if (widget.showTiles)
              TileLayer(
                urlTemplate: const String.fromEnvironment(
                  'TILE_URL',
                  defaultValue:
                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                ),
                userAgentPackageName: 'com.ahmetsenel.fiu.accessiblenavigation',
                maxNativeZoom: 19,
                maxZoom: 21,
              ),
            PolylineLayer(
              polylines: [
                if (!girne) ...[
                  if (services)
                    for (final line in data.serviceLines)
                      Polyline(
                        points: line,
                        color: amber,
                        strokeWidth: 3.5,
                        borderStrokeWidth: 1,
                        borderColor: Colors.white,
                      ),
                  for (final line in data.pedestrianLines)
                    Polyline(
                      points: line,
                      color: teal,
                      strokeWidth: 5,
                      borderStrokeWidth: 1,
                      borderColor: Colors.white,
                    ),
                  for (final line in data.pilotLines)
                    Polyline(
                      points: line,
                      color: ink,
                      strokeWidth: 5,
                      borderStrokeWidth: 1,
                      borderColor: Colors.white,
                    ),
                ] else ...[
                  if (alternative)
                    Polyline(
                      points: data.detour,
                      color: blue,
                      strokeWidth: 5,
                      borderStrokeWidth: 1.5,
                      borderColor: Colors.white,
                    ),
                  Polyline(
                    points: data.steps,
                    color: red,
                    strokeWidth: 7,
                    borderStrokeWidth: 2,
                    borderColor: Colors.white,
                  ),
                ],
              ],
            ),
            MarkerLayer(
              markers: [
                if (girne)
                  Marker(
                    point: LatLng(
                      (data.steps.first.latitude + data.steps.last.latitude) /
                          2,
                      (data.steps.first.longitude + data.steps.last.longitude) /
                          2,
                    ),
                    width: 80,
                    height: 80,
                    child: IgnorePointer(
                      child: Stack(
                        key: const ValueKey('survey-stairs-marker'),
                        alignment: Alignment.center,
                        children: [
                          Transform.translate(
                            offset: const Offset(0, -24),
                            child: pin('Steps', red),
                          ),
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: red,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (!campusFocus)
                  Marker(
                    point: const LatLng(35.329921, 33.361406),
                    width: 98,
                    height: 146,
                    child: Stack(
                      alignment: Alignment.topCenter,
                      children: [
                        const Positioned(
                          top: 42,
                          height: 26,
                          width: 2,
                          child: ColoredBox(color: ink),
                        ),
                        Tooltip(
                          message: 'Zoom to FIU',
                          child: FilledButton.icon(
                            key: const ValueKey('survey-fiu-focus'),
                            style: FilledButton.styleFrom(
                              backgroundColor: ink,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(86, 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                            ),
                            onPressed: () => frame(campus: true),
                            icon: const Icon(Icons.zoom_in, size: 18),
                            label: const Text(
                              'FIU',
                              textScaler: TextScaler.noScaling,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
        Positioned(
          top: 8,
          right: 8,
          child: Material(
            elevation: 2,
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            child: IconButton(
              tooltip: 'Fit study area',
              icon: const Icon(Icons.zoom_out_map, color: ink),
              onPressed: () => frame(),
            ),
          ),
        ),
        Positioned(
          bottom: 0,
          right: 0,
          child: Material(
            color: Colors.white,
            child: InkWell(
              onTap: () async {
                await launchUrl(
                  Uri.parse('https://www.openstreetmap.org/copyright'),
                );
              },
              child: const Padding(
                padding: EdgeInsets.all(5),
                child: Text(
                  '© OpenStreetMap contributors · ODbL',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(fontSize: 11, color: ink),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget details() => SingleChildScrollView(
    key: ValueKey('survey-details-$girne'),
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          girne ? 'Steps and nearby footpaths' : 'FIU and nearby streets',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            if (girne) ...[
              legend(red, 'Steps · ${data.stairsLength} m'),
              if (alternative)
                legend(blue, 'Other path · ${data.detourLength} m'),
            ] else ...[
              legend(ink, 'Campus pilot'),
              legend(teal, 'Pedestrian paths'),
              if (services) legend(amber, 'Other service roads'),
            ],
          ],
        ),
        SwitchListTile(
          key: const ValueKey('survey-toggle'),
          contentPadding: EdgeInsets.zero,
          title: Text(
            girne
                ? 'Show ${data.detourLength} m path'
                : 'Show other service roads',
          ),
          value: girne ? alternative : services,
          onChanged: (value) => setState(() {
            if (girne) {
              alternative = value;
            } else {
              services = value;
            }
          }),
        ),
        OutlinedButton.icon(
          key: const ValueKey('survey-compare'),
          icon: const Icon(Icons.compare_arrows),
          label: const Text('Compare profiles'),
          onPressed: () {
            Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => MobilityCheck(girne: girne),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        if (girne) ...[
          if (alternative)
            const Text(
              'OpenStreetMap shows steps with no ramp here. The four footpaths around them have no mapped stairs.',
            )
          else
            const Text('OpenStreetMap shows steps with no ramp here.'),
          const SizedBox(height: 10),
          const Text(
            'Wheelchair access unknown',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const Text(
            'Slope, clear width, kerbs and travel direction still need checking.',
          ),
          const SizedBox(height: 8),
          const Text(
            'OSM way 638710929 · Distances are horizontal map estimates. The vertical rise is unknown.',
          ),
        ] else ...[
          const Text(
            'The map shows ${data.nodeCount} points. Route planning is limited to the original campus network.',
          ),
          const SizedBox(height: 10),
          const Text(
            'Pedestrian access on campus and nearby service roads is unconfirmed.',
          ),
          const SizedBox(height: 10),
          const Text(
            'FIU · OpenStreetMap reports limited wheelchair access. Entrances are unverified.',
          ),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Path preview')),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              children: [
                for (final city in [false, true])
                  ChoiceChip(
                    key: ValueKey(city ? 'survey-girne' : 'survey-fiu'),
                    label: Text(city ? 'Girne' : 'FIU area'),
                    selected: girne == city,
                    onSelected: (_) => setState(() {
                      girne = city;
                      campusFocus = false;
                      revision++;
                    }),
                  ),
              ],
            ),
          ),
          const ColoredBox(
            color: Color(0xfffff3d3),
            child: SizedBox(
              width: double.infinity,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                child: Text(
                  'Unverified paths · Do not use for navigation.',
                  style: TextStyle(color: Color(0xff654500)),
                ),
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                if (box.maxWidth >= 800 ||
                    (box.maxHeight < 330 && box.maxWidth >= 520)) {
                  return Row(
                    children: [
                      Expanded(flex: 5, child: map()),
                      Expanded(flex: 3, child: details()),
                    ],
                  );
                }
                return Column(
                  children: [
                    Expanded(flex: 5, child: map()),
                    Expanded(flex: 4, child: details()),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
