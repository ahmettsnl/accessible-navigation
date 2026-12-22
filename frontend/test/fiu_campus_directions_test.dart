import 'dart:convert';

import 'package:accessible_navigation/fiu_campus/main.dart' as campus;
import 'package:accessible_navigation/fiu_pilot/api.dart';
import 'package:accessible_navigation/fiu_campus/directions.dart';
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
  const a = LatLng(35, 33), b = LatLng(35.001, 33), c = LatLng(35.001, 33.001);
  List<CampusLeg> legs(List<LatLng> path) =>
      campusLegs(Journey([for (final p in path) StopPoint(1, '', p)], 100, []));
  test('North to east turns right', () {
    final l = legs([a, b, c]);
    expect(l.first.heading, 'north');
    expect(l[1].move, CampusMove.right);
    expect(l[1].path, [b, c]);
    expect(l.last.move, CampusMove.arrive);
  });
  test('Reverse direction turns left', () {
    final l = legs([c, b, a]);
    expect(l.first.heading, 'west');
    expect(l[1].move, CampusMove.left);
  });
  test('Repeated coordinates and small bends stay together', () {
    final l = legs([a, b, b, const LatLng(35.002, 33.00001)]);
    expect(l.length, 2);
    expect(l.first.path.length, 3);
  });
  test(
    'U turn stays separate',
    () => expect(legs([a, b, a])[1].move, CampusMove.back),
  );
  test('Leg lengths preserve the API total', () {
    final l = legs([a, b, c]);
    expect(l.first.metres, greaterThan(l[1].metres));
    expect(l.first.metres + l[1].metres, closeTo(100, 0.001));
  });
  test('No movement produces no turn', () {
    expect(legs([]), isEmpty);
    expect(
      legs([a, a]).single.instruction('Library'),
      'End of route · Library',
    );
  });
  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets(
      'Campus instructions reset after route changes at ${size.width}',
      (t) async {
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

        await tap(key('from'));
        await tap(find.text('West road · south end'));
        await tap(key('to'));
        await tap(find.text('East road · south end'));
        await tap(key('calculate'));
        expect(calls, 1);
        await tap(key('compareRoutes'));
        await tap(key('choice-alternative'));
        expect(find.text('180.0 m'), findsOneWidget);
        expect(find.text('Narrow passage'), findsOneWidget);
        expect(find.text('Directions · 1 of 3'), findsOneWidget);
        await tap(key('campusNext'));
        expect(find.textContaining('Turn right'), findsOneWidget);
        await tap(key('campusPrevious'));
        expect(find.text('Directions · 1 of 3'), findsOneWidget);
        await tap(key('campusNext'));
        await tap(key('choice-recommended'));
        expect(find.text('Directions · 1 of 2'), findsOneWidget);
        await tap(key('campusNext'));
        expect(find.textContaining('End of route'), findsOneWidget);
        await tap(key('campusNext'));
        expect(find.text('Directions · 1 of 2'), findsOneWidget);
        expect(find.text('125.0 m'), findsOneWidget);
        expect(find.text('Narrow passage'), findsNothing);
        expect(calls, 2);
        await tap(key('routePreferences'));
        await tap(key('avoidStairs'));
        await tap(key('applyPreferences'));
        expect(key('choice-recommended'), findsNothing);
        expect(find.text('125.0 m'), findsNothing);
        expect(t.takeException(), isNull);
      },
    );
  }
}
