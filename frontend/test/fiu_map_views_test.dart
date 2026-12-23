import "package:accessible_navigation/fiu_campus/map_views.dart";
import "package:accessible_navigation/fiu_campus/plan.dart";
import 'dart:convert';

import 'package:accessible_navigation/fiu_campus/main.dart' as campus;
import 'package:accessible_navigation/fiu_pilot/api.dart';
import 'package:accessible_navigation/fiu_campus/places.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

const points = {
  81: StopPoint(81, 'West', LatLng(35.3294139, 33.3610304)),
  92: StopPoint(92, 'Turn', LatLng(35.330284, 33.3613907)),
  95: StopPoint(95, 'East', LatLng(35.3294677, 33.3619863)),
};
const primary = {
  'profile': 'standard',
  'node_ids': [81, 95],
  'total_distance': 125,
  'warnings': [],
};
const other = {
  'profile': 'standard',
  'node_ids': [81, 92, 95],
  'total_distance': 180,
  'warnings': [
    {'message': 'Narrow passage'},
  ],
};
const options = [
  {'kind': 'recommended', 'route': primary},
  {'kind': 'alternative', 'route': other},
];
http.Response reply(Object data, [int code = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(data)), code);

void main() {
  final front = pointName(points[92]!);
  final park = pointName(const StopPoint(9, '', LatLng(35.3302739, 33.362002)));
  test('FIU front works in English and Turkish', () {
    expect(front, 'FIU front · centre');
    for (final q in [
      'KAMPÜS ÖNÜ',
      'kampus onu',
      'campus front',
      'north of building',
      'Bina kuzeyi',
    ]) {
      expect(matchesCampusPlace(front, 92, q), isTrue, reason: q);
    }
  });
  test('Parking works with Turkish, English and old labels', () {
    for (final q in [
      'parking',
      'car park',
      'otopark',
      'otopark kuzeydoğu',
      'parking northeast',
    ]) {
      expect(matchesCampusPlace(park, 9, q), isTrue, reason: q);
    }
    expect(matchesCampusPlace(front, 92, 'otopark'), isFalse);
  });
  test('Exact point ID search avoids prefix matches', () {
    expect(matchesCampusPlace(park, 9, '#9'), isTrue);
    expect(matchesCampusPlace(front, 92, '#9'), isFalse);
  });
  test('Unmapped places keep their own label', () {
    const p = StopPoint(1, 'Office', LatLng(35, 33));
    expect(pointName(p), p.label);
    expect(matchesCampusPlace(p.label, 1, 'kampüs önü'), isFalse);
  });
  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('Change views without losing a route at ${size.width}', (
      t,
    ) async {
      await t.binding.setSurfaceSize(size);
      addTearDown(() => t.binding.setSurfaceSize(null));
      var calls = 0;
      final client = MockClient((req) async {
        if (req.method == 'GET') {
          return reply([
            for (final p in points.values)
              {
                'id': p.id,
                'area_id': 36,
                'is_active': true,
                'latitude': p.position.latitude,
                'longitude': p.position.longitude,
              },
          ]);
        }
        calls++;
        return req.url.path == '/routes/calculate'
            ? reply(primary)
            : reply(options);
      });
      await t.pumpWidget(
        MaterialApp(
          home: campus.PilotPage(transport: client, showTiles: false),
        ),
      );
      await t.pumpAndSettle();
      Finder key(String id) => find.byKey(ValueKey(id));
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(key('mapViews'));
      await tap(key('view-satellite'));
      expect(find.text('FIU plan'), findsOneWidget);
      await tap(key('focusSatelliteCampus'));
      expect(find.byType(CampusPlan), findsOneWidget);
      expect(key('satelliteCredits'), findsNothing);
      expect(calls, 0);
      await tap(key('from'));
      await tap(find.text('West road · south end'));
      await tap(key('to'));
      await tap(find.text('East road · south end'));
      await tap(key('calculate'));
      expect(calls, 1);
      await tap(key('campusNext'));
      for (final view in ['contrast', 'satellite', 'street', 'plan']) {
        await tap(key('mapViews'));
        await tap(key('view-$view'));
        expect(
          key('satelliteCredits'),
          view == 'satellite' ? findsOneWidget : findsNothing,
        );
        expect(calls, 1);
        expect(find.text('125.0 m'), findsOneWidget);
        expect(find.text('Directions · 2 of 2'), findsOneWidget);
        expect(
          find.byType(ContrastPlan),
          view == 'contrast' ? findsOneWidget : findsNothing,
        );
        expect(
          find.byType(CampusPlan),
          view == 'plan' ? findsOneWidget : findsNothing,
        );
      }
      await tap(key('buildingAccess'));
      expect(find.text('Not verified'), findsNWidgets(3));
      await tap(find.text('Close'));
      expect(calls, 1);
      expect(t.takeException(), isNull);
    });
  }
}
