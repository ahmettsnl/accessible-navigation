import 'package:accessible_navigation/fiu_campus/map_views.dart';
import 'package:accessible_navigation/fiu_campus/satellite_layer.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('Satellite uses EOX WMTS rows before columns', () {
    expect(
      fiuSatelliteUrl
          .replaceAll('{z}', '15')
          .replaceAll('{x}', '19420')
          .replaceAll('{y}', '12942'),
      'https://tiles.maps.eox.at/wmts/1.0.0/s2cloudless-2025_3857/default/g/15/12942/19420.jpg',
    );
    expect(CampusView.satellite.detail, contains('2025'));
  });

  test('External maps use a fixed campus centre and no routing parameters', () {
    for (final traffic in [true, false]) {
      final uri = fiuExternalMap(traffic: traffic);
      expect(uri.scheme, 'https');
      expect(uri.host, 'www.google.com');
      expect(uri.queryParameters, {
        'api': '1',
        'map_action': 'map',
        'center': '35.329921,33.361406',
        'zoom': traffic ? '15' : '18',
        'basemap': traffic ? 'roadmap' : 'satellite',
        if (traffic) 'layer': 'traffic',
      });
    }
  });

  testWidgets('Attribution explains limitations on narrow screens', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 600);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: SatelliteCredit())),
      ),
    );
    await t.tap(find.byKey(const ValueKey('satelliteCredits')));
    await t.pumpAndSettle();
    expect(find.textContaining('cannot confirm steps'), findsOneWidget);
    expect(find.text('CC BY-NC-SA 4.0'), findsOneWidget);
    expect(find.text('EOX::Maps'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Overview groups points and closer zoom draws the campus overlay',
    (t) async {
      final controller = MapController();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlutterMap(
              mapController: controller,
              options: const MapOptions(
                initialCenter: satelliteCentre,
                initialZoom: satelliteOverviewZoom,
              ),
              children: [
                const SatelliteOutline(),
                SatellitePoints(
                  points: const Center(child: Text('Individual points')),
                  focus: () {
                    controller.move(satelliteCentre, 18);
                  },
                ),
              ],
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Individual points'), findsNothing);
      expect(find.byKey(const ValueKey('satelliteBoundary')), findsOneWidget);
      expect(find.byKey(const ValueKey('satellitePlanDetail')), findsNothing);
      await t.tap(find.byKey(const ValueKey('focusSatelliteCampus')));
      await t.pumpAndSettle();
      expect(find.text('Individual points'), findsOneWidget);
      expect(find.byKey(const ValueKey('satellitePlanDetail')), findsOneWidget);
      expect(find.byKey(const ValueKey('satelliteBoundary')), findsNothing);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
}
