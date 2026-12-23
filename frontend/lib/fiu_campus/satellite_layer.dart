import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../fiu_archimap/geometry.dart' as g;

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
  const FiuTrafficLink({super.key});

  @override
  Widget build(BuildContext context) => ListTile(
    key: const ValueKey('fiuTraffic'),
    leading: const Icon(Icons.traffic_outlined),
    title: const Text('Traffic near FIU'),
    subtitle: const Text('Opens Google Maps · Coverage may vary'),
    trailing: const Icon(Icons.open_in_new),
    onTap: () => _open(context, fiuExternalMap(traffic: true)),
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

  @override
  Widget build(BuildContext context) => TileLayer(
    urlTemplate: fiuSatelliteUrl,
    userAgentPackageName: 'com.ahmetsenel.fiu.accessiblenavigation',
    maxNativeZoom: 15,
    maxZoom: 21,
    panBuffer: 0,
    keepBuffer: 1,
    errorTileCallback: (tile, error, trace) => report(),
  );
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
        polygons: detailed ? _detail : _shapes,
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
  const SatelliteCredit({super.key});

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
      child: const Padding(
        padding: EdgeInsets.symmetric(vertical: 7, horizontal: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.info_outline, size: 16),
            SizedBox(width: 4),
            Flexible(
              child: Text(
                'EOX · Sentinel-2 2025 · © OpenStreetMap contributors',
                style: TextStyle(fontSize: 11, color: Color(0xff103440)),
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
          const Text('2025 imagery · Campus details from archiMap'),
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
