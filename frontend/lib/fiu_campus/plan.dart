import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import '../fiu_archimap/geometry.dart' as g;
import 'package:latlong2/latlong.dart';

// Visual context only. Never pass DXF geometry to the routing API.
const forest = Color(0xFF00685E);

final _areas = [
  Polygon(
    points: g.campus,
    color: const Color(0x3521A681),
    borderColor: const Color(0xAA21866D),
    borderStrokeWidth: 1.4,
  ),
  Polygon(points: g.parking, color: const Color(0x435A82CF)),
  for (final p in g.crowns) Polygon(points: p, color: const Color(0x5548A373)),
];
final _street = Polygon(
  points: g.roads.first,
  holePointsList: g.roads.skip(1).toList(),
  color: const Color(0x108FA2AB),
  borderColor: const Color(0x49738B99),
  borderStrokeWidth: 0.8,
);
final _blocks = [
  for (final entry in g.buildings.asMap().entries)
    Polygon(
      points: entry.value,
      color: entry.key == g.fiuBuildingIndex
          ? const Color(0xAA007969)
          : const Color(0x37658EA3),
      borderStrokeWidth: 1,
      borderColor: entry.key == g.fiuBuildingIndex
          ? const Color(0xFF034F46)
          : const Color(0x668496A4),
    ),
];

class CampusPlan extends StatelessWidget {
  const CampusPlan({super.key});
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Stack(
      fit: StackFit.expand,
      children: [
        PolygonLayer(polygons: _areas),
        PolygonLayer(polygons: [_street], simplificationTolerance: 0),
        PolygonLayer(polygons: _blocks),
        PolylineLayer(
          polylines: [
            for (final p in g.dividers)
              Polyline(
                points: p,
                color: const Color(0x80D9B677),
                strokeWidth: 1.5,
              ),
          ],
        ),
        MarkerLayer(
          markers: [
            Marker(
              point: const LatLng(35.329921, 33.361406),
              width: 42,
              height: 24,
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: forest,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    child: Text(
                      'FIU',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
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
