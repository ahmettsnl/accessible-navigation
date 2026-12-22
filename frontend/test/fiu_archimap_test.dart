import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

// ignore: avoid_relative_lib_imports
import '../lib/fiu_archimap/geometry.dart' as g;
// ignore: avoid_relative_lib_imports
import '../lib/fiu_archimap/plan.dart';

void main() {
  test('FIU layer and polygon counts', () {
    expect(g.sheet, hasLength(4));
    expect(g.buildings, hasLength(83));
    expect(g.crowns, hasLength(407));
    expect(g.roads, hasLength(5));
    expect(g.dividers, hasLength(9));
    expect(g.buildings[g.fiuBuildingIndex], hasLength(4));
  });
  test('Local coordinates stay near Girne', () {
    for (final p in [
      g.sheet,
      g.campus,
      g.parking,
      ...g.buildings,
      ...g.roads,
      ...g.dividers,
      ...g.crowns,
    ].expand((p) => p)) {
      expect(p.latitude, inInclusiveRange(35.327, 35.332));
      expect(p.longitude, inInclusiveRange(33.359, 33.364));
    }
  });
  for (final size in [const Size(360, 300), const Size(1024, 640)]) {
    testWidgets('Campus layer • ${size.width} px', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlutterMap(
              options: const MapOptions(
                initialCenter: LatLng(35.32992, 33.3614),
                initialZoom: 17,
              ),
              children: const [CampusPlan()],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('FIU'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
