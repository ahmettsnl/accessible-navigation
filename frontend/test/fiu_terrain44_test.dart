import 'dart:convert';

import 'package:accessible_navigation/fiu_campus/main.dart' show PilotPage;
import 'package:accessible_navigation/fiu_campus/terrain_data.dart';
import 'package:accessible_navigation/fiu_pilot/api.dart' show StopPoint;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('Snapshot is closed and every link has a positive length', () {
    expect(terrainPoints, hasLength(20));
    expect(terrainLinks, hasLength(20));
    final seen = <(int, int)>{};
    for (final (a, b, m) in terrainLinks) {
      expect(m, greaterThan(0));
      expect(m.isFinite, isTrue);
      expect(a, isNot(b));
      expect(seen.add(a < b ? (a, b) : (b, a)), isTrue);
      for (final i in [a, b]) {
        expect(terrainPoints[i]!.height.isFinite, isTrue);
      }
    }
  });

  test('All 380 directed pairs have simple paths and reversible grades', () {
    for (final a in terrainPoints.keys) {
      for (final b in terrainPoints.keys) {
        if (a == b) continue;
        final paths = terrainPaths(a, b);
        expect(paths.length, inInclusiveRange(1, 2));
        expect(paths.first.metres, lessThanOrEqualTo(paths.last.metres));
        final reverse = terrainPaths(b, a);
        for (final (i, p) in paths.indexed) {
          expect(p.legs.first.from, a);
          expect(p.legs.last.to, b);
          expect({a, ...p.legs.map((l) => l.to)}.length, p.legs.length + 1);
          expect(p.grade, closeTo(-reverse[i].grade, 1e-8));
          expect(p.metres, closeTo(reverse[i].metres, 1e-8));
        }
      }
    }
  });

  test('West corner to west bend uses the length-weighted net change', () {
    final p = terrainPaths(12, 9).first;
    expect(p.legs.map((s) => s.to), [11, 10, 9]);
    expect(p.metres, closeTo(94.72, 1e-6));
    expect(p.rise, closeTo(1.06517, 1e-5));
    expect(p.grade, closeTo(1.12454, 0.0001));
    expect(p.legs[1].grade, closeTo(2.05, 0.01));
  });

  test('Unknown or equal endpoints cannot produce a path', () {
    expect(terrainPaths(1, 1), isEmpty);
    expect(terrainPaths(21, 12), isEmpty);
    expect(snapshotPoint(const StopPoint(12, '', LatLng(0, 0))), isNull);
    expect(
      snapshotPoint(const StopPoint(111, '', LatLng(35.330284, 33.3613907))),
      11,
    );
  });

  for (final size in [
    const Size(320, 640),
    const Size(390, 844),
    const Size(1280, 800),
  ]) {
    testWidgets(
      'EngelsizRota planner without terrain preview at ${size.width}',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = size;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        var calls = 0;
        final client = MockClient((request) async {
          calls++;
          expect(request.method, 'GET');
          return http.Response(
            jsonEncode([
              for (final i in [12, 9])
                {
                  'id': 100 + i,
                  'area_id': 36,
                  'is_active': true,
                  'latitude': terrainPoints[i]!.lat,
                  'longitude': terrainPoints[i]!.lon,
                },
            ]),
            200,
          );
        });
        await t.pumpWidget(
          MaterialApp(home: PilotPage(transport: client, showTiles: false)),
        );
        await t.pumpAndSettle();
        expect(find.text('EngelsizRota'), findsOneWidget);
        expect(find.byKey(const ValueKey('terrainPreview')), findsNothing);
        expect(find.textContaining('Explore terrain'), findsNothing);
        expect(find.byKey(const ValueKey('buildingAccess')), findsOneWidget);
        expect(find.byKey(const ValueKey('calculate')), findsOneWidget);
        expect(calls, 1);
        expect(t.takeException(), isNull);
      },
    );
  }
}
