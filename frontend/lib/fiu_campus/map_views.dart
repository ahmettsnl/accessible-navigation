import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'survey_page.dart';
import 'weather_panel.dart';
import 'satellite_layer.dart';
import '../fiu_archimap/geometry.dart' as g;

export '../fiu_indoor/entrance_access.dart' show showFiuAccess;

enum CampusView {
  plan('ArchiMap', Icons.layers, 'Street map with the FIU campus plan'),
  street('Street', Icons.map_outlined, 'Street names and nearby places'),
  satellite(
    'Satellite',
    Icons.satellite_alt_outlined,
    'Sentinel-2 · 2025 overview · Limited detail',
  ),
  contrast(
    'Contrast',
    Icons.contrast,
    'High contrast · Simplified campus plan',
  );

  final String title, detail;
  final IconData icon;
  const CampusView(this.title, this.icon, this.detail);
}

Future<CampusView?> chooseView(
  BuildContext context,
  CampusView selected, {
  String profile = 'standard',
}) => showModalBottomSheet<CampusView>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  builder: (ctx) => SafeArea(
    child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'Map view',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            for (final view in CampusView.values)
              ListTile(
                key: ValueKey('view-${view.name}'),
                leading: Icon(view.icon),
                title: Text(view.title),
                subtitle: Text(
                  view == CampusView.satellite
                      ? (fiuHasImageryKey
                            ? 'MapTiler imagery · Detail varies by area'
                            : '2025 satellite overview · Zoom in for the campus plan')
                      : view.detail,
                ),
                selected: selected == view,
                trailing: selected == view
                    ? const Icon(Icons.check_circle)
                    : null,
                onTap: () => Navigator.pop(ctx, view),
              ),
            const Divider(),
            ListTile(
              key: const ValueKey('weatherMenu'),
              leading: const Icon(Icons.cloud_outlined),
              title: const Text('Campus weather'),
              subtitle: const Text('Temperature and precipitation outlook'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.pop(ctx);
                showCampusWeather(context, profile);
              },
            ),
            ListTile(
              key: const ValueKey('openSurvey'),
              leading: const Icon(Icons.explore_outlined),
              title: const Text('Path preview'),
              subtitle: const Text('FIU area and Girne · Unverified paths'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(ctx).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => SurveyPage(profile: profile),
                  ),
                );
              },
            ),
            const FiuTrafficLink(),
          ],
        ),
      ),
    ),
  ),
);

class ContrastPlan extends StatelessWidget {
  const ContrastPlan({super.key});
  static final shapes = [
    Polygon(
      points: g.campus,
      color: const Color(0xfff6faf9),
      borderColor: const Color(0xff445962),
      borderStrokeWidth: 2,
    ),
    Polygon(
      points: g.parking,
      color: const Color(0xffffde88),
      borderColor: const Color(0xff765600),
      borderStrokeWidth: 2,
    ),
    Polygon(
      points: g.roads.first,
      holePointsList: g.roads.skip(1).toList(),
      color: Colors.white,
      borderStrokeWidth: 1.5,
      borderColor: const Color(0xff516468),
    ),
    for (final b in g.buildings.asMap().entries)
      Polygon(
        points: b.value,
        color: b.key == g.fiuBuildingIndex
            ? const Color(0xff082d38)
            : const Color(0xff697981),
        borderStrokeWidth: 1,
        borderColor: Colors.black,
      ),
  ];
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Color(0xffdae2e4)),
        PolygonLayer(polygons: shapes, simplificationTolerance: 0),
        MarkerLayer(
          markers: [
            Marker(
              point: const LatLng(35.329921, 33.361406),
              width: 44,
              height: 26,
              child: const ColoredBox(
                color: Color(0xff082d38),
                child: Center(
                  child: Text(
                    'FIU',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
