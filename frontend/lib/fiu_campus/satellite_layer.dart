import 'dart:convert';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../fiu_archimap/geometry.dart' as g;
import 'traffic_page.dart';

const _imageryKey = String.fromEnvironment('MAPTILER_KEY');
bool get fiuHasImageryKey => _imageryKey.trim().isNotEmpty;

bool fiuPlanAt(double zoom, {required bool hasKey}) => !hasKey && zoom >= 16;

String fiuImageryTemplate(String key) {
  if (key.trim().isEmpty) return fiuSatelliteUrl;
  return 'https://api.maptiler.com/tiles/satellite-v2/{z}/{x}/{y}.jpg'
      '?key=${Uri.encodeQueryComponent(key.trim())}';
}

// WMTS matrix g uses row (y) before column (x).
const fiuSatelliteUrl =
    'https://tiles.maps.eox.at/wmts/1.0.0/s2cloudless-2025_3857/default/g/{z}/{y}/{x}.jpg';
const satelliteCentre = LatLng(35.329921, 33.361406);
const satelliteOverviewZoom = 14.0;

Uri fiuExternalMap({required bool traffic}) =>
    Uri.https('www.google.com', '/maps/@', {
      'api': '1',
      'map_action': 'map',
      'center': '35.329921,33.361406',
      'zoom': traffic ? '15' : '18',
      'basemap': traffic ? 'roadmap' : 'satellite',
      if (traffic) 'layer': 'traffic',
    });

Future<void> _open(BuildContext context, Uri link) async {
  try {
    if (await launchUrl(link)) return;
  } catch (_) {
    // A browser may block opening a new tab.
  }
  if (!context.mounted) return;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    const SnackBar(content: Text('Could not open the external map or source.')),
  );
}

class FiuTrafficLink extends StatelessWidget {
  const FiuTrafficLink({super.key, this.mapBuilder});
  final Widget Function(Uri uri)? mapBuilder;

  @override
  Widget build(BuildContext context) => ListTile(
    key: const ValueKey('fiuTraffic'),
    leading: const Icon(Icons.traffic_outlined),
    title: const Text('Traffic near FIU'),
    subtitle: const Text('Road traffic in the app · Coverage varies'),
    trailing: const Icon(Icons.chevron_right),
    onTap: () {
      final nav = Navigator.of(context);
      if (ModalRoute.of(context) is PopupRoute) nav.pop();
      nav.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => FiuTrafficPage(mapBuilder: mapBuilder),
        ),
      );
    },
  );
}

class SatelliteTiles extends StatefulWidget {
  const SatelliteTiles({super.key, required this.onUnavailable});
  final VoidCallback onUnavailable;
  @override
  State<SatelliteTiles> createState() => _SatelliteTilesState();
}

class _SatelliteTilesState extends State<SatelliteTiles> {
  bool reported = false;

  void report() {
    if (!mounted || reported) return;
    reported = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onUnavailable();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  bool usingPlan = false;

  @override
  Widget build(BuildContext context) {
    final closePlan = fiuPlanAt(
      MapCamera.of(context).zoom,
      hasKey: fiuHasImageryKey,
    );
    usingPlan = closePlan;
    return TileLayer(
      key: ValueKey(closePlan ? 'street-under-plan' : 'imagery'),
      urlTemplate: closePlan
          ? const String.fromEnvironment(
              'TILE_URL',
              defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            )
          : fiuImageryTemplate(_imageryKey),
      userAgentPackageName: 'com.ahmetsenel.fiu.accessiblenavigation',
      maxNativeZoom: closePlan ? 19 : (fiuHasImageryKey ? 21 : 15),
      maxZoom: 21,
      panBuffer: 0,
      keepBuffer: 1,
      errorTileCallback: (tile, error, trace) {
        if (!mounted) return;
        if (usingPlan == closePlan) report();
      },
    );
  }
}

class SatelliteOutline extends StatelessWidget {
  const SatelliteOutline({super.key});
  static final _shapes = [
    Polygon(
      points: g.campus,
      color: Colors.transparent,
      borderColor: const Color(0xff092d36),
      borderStrokeWidth: 5,
    ),
    Polygon(
      points: g.campus,
      color: Colors.transparent,
      borderColor: const Color(0xff8bffe0),
      borderStrokeWidth: 2.5,
    ),
    Polygon(
      points: g.buildings[g.fiuBuildingIndex],
      color: const Color(0x35002c38),
      borderColor: Colors.white,
      borderStrokeWidth: 2,
    ),
  ];

  static final _detail = [
    Polygon(
      points: g.campus,
      color: const Color(0xc1d8f3e5),
      borderColor: const Color(0xff00584f),
      borderStrokeWidth: 2.5,
    ),
    Polygon(
      points: g.roads.first,
      holePointsList: g.roads.skip(1).toList(),
      color: const Color(0xb5ffffff),
      borderColor: const Color(0x9971838d),
      borderStrokeWidth: 1,
    ),
    Polygon(
      points: g.parking,
      color: const Color(0xc7b7dcff),
      borderColor: const Color(0xff38658c),
      borderStrokeWidth: 1.2,
    ),
    for (final entry in g.buildings.asMap().entries)
      Polygon(
        points: entry.value,
        color: entry.key == g.fiuBuildingIndex
            ? const Color(0xe600756a)
            : const Color(0x7794adb6),
        borderColor: entry.key == g.fiuBuildingIndex
            ? const Color(0xff003e39)
            : const Color(0xa6ffffff),
        borderStrokeWidth: entry.key == g.fiuBuildingIndex ? 2.0 : 1.0,
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final detailed = MapCamera.of(context).zoom >= 16;
    return IgnorePointer(
      child: PolygonLayer(
        key: ValueKey(detailed ? 'satellitePlanDetail' : 'satelliteBoundary'),
        polygons: detailed && !fiuHasImageryKey ? _detail : _shapes,
        simplificationTolerance: 0,
      ),
    );
  }
}

// At the regional scale the twenty individual targets overlap.
class SatellitePoints extends StatelessWidget {
  const SatellitePoints({super.key, required this.points, required this.focus});
  final Widget points;
  final VoidCallback focus;

  @override
  Widget build(BuildContext context) {
    if (MapCamera.of(context).zoom >= 17) return points;
    return MarkerLayer(
      markers: [
        Marker(
          point: satelliteCentre,
          width: 124,
          height: 48,
          child: Tooltip(
            message: 'Open the FIU campus plan',
            child: FilledButton(
              key: const ValueKey('focusSatelliteCampus'),
              onPressed: focus,
              style: FilledButton.styleFrom(
                padding: EdgeInsets.zero,
                backgroundColor: const Color(0xff103440),
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white, width: 2),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.map_outlined, size: 20),
                  SizedBox(width: 4),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('FIU plan', maxLines: 1),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class SatelliteCredit extends StatelessWidget {
  const SatelliteCredit({super.key, this.plan = false});
  final bool plan;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    child: InkWell(
      key: const ValueKey('satelliteCredits'),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => const _SatelliteInfo(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.info_outline, size: 16),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                plan
                    ? 'ArchiMap · © OpenStreetMap contributors'
                    : 'EOX · Sentinel-2 2025 · © OpenStreetMap contributors',
                style: const TextStyle(fontSize: 11, color: Color(0xff103440)),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SatelliteInfo extends StatelessWidget {
  const _SatelliteInfo();
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Satellite imagery',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const Text(
            'EOX 2025 overview. Zoom in for the ArchiMap plan and street map.',
          ),
          const SizedBox(height: 8),
          const Text(
            'The image is not live. Campus and building outlines are approximate. '
            'Zooming in cannot confirm steps, ramps or safe access.',
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _open(context, fiuExternalMap(traffic: false)),
            icon: const Icon(Icons.open_in_new),
            label: const Text('View FIU in Google Maps'),
          ),
          const Text('The link shares the fixed campus centre only.'),
          const Divider(height: 28),
          const Text(
            'EOxCloudless by EOX IT Services GmbH. Contains modified Copernicus Sentinel data 2025. '
            'Campus overlays from archiMap and OpenStreetMap.',
          ),
          for (final item in const [
            ('EOxCloudless', 'https://cloudless.eox.at/'),
            ('EOX::Maps', 'https://maps.eox.at/'),
            (
              'CC BY-NC-SA 4.0',
              'https://creativecommons.org/licenses/by-nc-sa/4.0/',
            ),
            (
              '© OpenStreetMap contributors',
              'https://www.openstreetmap.org/copyright',
            ),
          ])
            TextButton.icon(
              onPressed: () => _open(context, Uri.parse(item.$2)),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: Text(item.$1),
            ),
        ],
      ),
    ),
  );
}

/// This is the final, unrotated child of FlutterMap, above its markers.
class FiuImageryCredits extends StatelessWidget {
  const FiuImageryCredits({super.key});

  @override
  Widget build(BuildContext context) {
    final zoom = MapCamera.of(context).zoom;
    return Align(
      alignment: Alignment.bottomRight,
      child: fiuHasImageryKey
          ? const MapTilerCredit()
          : SatelliteCredit(plan: fiuPlanAt(zoom, hasKey: false)),
    );
  }
}

class MapTilerCredit extends StatelessWidget {
  const MapTilerCredit({super.key});
  // Official logo from https://api.maptiler.com/resources/logo.svg
  static final _logo = base64Decode(
    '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',
  );
  static const _style = TextStyle(
    fontSize: 11,
    color: Color(0xff103440),
    decoration: TextDecoration.underline,
  );

  @override
  Widget build(BuildContext context) => Material(
    key: const ValueKey('satelliteCredits'),
    color: Colors.white,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          InkWell(
            onTap: () => _open(context, Uri.parse('https://www.maptiler.com/')),
            child: ColoredBox(
              color: const Color(0xff103440),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Image.memory(
                  _logo,
                  width: 67,
                  height: 20,
                  semanticLabel: 'MapTiler website',
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 6,
              children: [
                for (final item in const [
                  ('© MapTiler', 'https://www.maptiler.com/copyright/'),
                  (
                    '© OpenStreetMap contributors',
                    'https://www.openstreetmap.org/copyright',
                  ),
                ])
                  InkWell(
                    onTap: () => _open(context, Uri.parse(item.$2)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Text(item.$1, style: _style),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
