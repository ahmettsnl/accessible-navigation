import 'dart:convert';
import 'package:accessible_navigation/fiu_campus/main.dart' show PilotPage;
import 'package:accessible_navigation/fiu_campus/terrain_data.dart';
import 'package:accessible_navigation/fiu_pilot/api.dart';
import 'package:accessible_navigation/fiu_pilot/route_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

// FastAPI fixture response with remapped point IDs.
Map<String, dynamic> payload() =>
    jsonDecode(
          r'''{"mode": "estimated", "profile": "wheelchair", "access_verified": false, "options": [{"kind": "best_score", "node_ids": [110, 116, 120, 118, 119], "total_distance": 66.19, "score": 79.0091, "grade_cost": 4.4571, "surface_cost": 8.362, "report_cost": 0.0, "max_section_grade": 2.4865, "short_sections": 3, "widths_unknown": 4, "wheelchair_unknown": 4, "warnings": []}, {"kind": "shortest", "node_ids": [110, 109, 108, 107, 117, 119], "total_distance": 64.31, "score": 83.1107, "grade_cost": 5.9387, "surface_cost": 12.862, "report_cost": 0.0, "max_section_grade": 3.0515, "short_sections": 4, "widths_unknown": 5, "wheelchair_unknown": 5, "warnings": []}]}''',
        )
        as Map<String, dynamic>;

final points = {
  for (final p in terrainPoints.entries)
    p.key + 100: StopPoint(p.key + 100, '', LatLng(p.value.lat, p.value.lon)),
};
http.Response reply(Object value, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(value)), status);
Finder key(String id) => find.byKey(ValueKey(id));
Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  test(
    'Estimation posts only endpoints, profile, consent and selected filters',
    () async {
      final api = PilotApi(
        MockClient((r) async {
          expect(r.url.path, '/routes/estimated');
          expect(jsonDecode(r.body), {
            'start_node_id': 110,
            'end_node_id': 119,
            'profile': 'wheelchair',
            'acknowledge_unverified': true,
            'preferences': {'max_slope': 4},
          });
          return reply(payload());
        }),
      );
      final result = await api.estimates(
        points,
        110,
        119,
        'wheelchair',
        preferences: const RoutePreferences(maxSlope: 4),
      );
      expect(result.first.path.metres, 66.19);
      expect(result.last.path.metres, 64.31);
      expect(result.first.score, lessThan(result.last.score));
    },
  );

  test(
    'Rejects missing warning flags, unsafe claims and invalid paths',
    () async {
      for (final item in [
        payload()..remove('mode'),
        payload()..['access_verified'] = true,
        payload()..['profile'] = 'crutches',
        payload()..['options'][0]['score'] = 1,
        payload()..['options'][0]['node_ids'] = [110, 110, 119],
        payload()..['options'][0]['widths_unknown'] = 20,
      ]) {
        final api = PilotApi(MockClient((_) async => reply(item)));
        await expectLater(
          api.estimates(points, 110, 119, 'wheelchair'),
          throwsA(isA<PilotError>()),
        );
      }
    },
  );

  test(
    'A missing endpoint never retries the strict planner as an estimate',
    () async {
      var calls = 0;
      final api = PilotApi(
        MockClient((r) async {
          calls++;
          return reply({'detail': 'Not Found'}, 404);
        }),
      );
      await expectLater(
        api.estimates(points, 110, 119, 'wheelchair'),
        throwsA(
          isA<PilotError>().having(
            (e) => e.message,
            'message',
            contains('API version'),
          ),
        ),
      );
      expect(calls, 1);
    },
  );

  for (final size in [const Size(360, 780), const Size(1280, 800)]) {
    testWidgets(
      'Consent, alternatives, no tracking and reset at ${size.width}',
      (t) async {
        await t.binding.setSurfaceSize(size);
        addTearDown(() => t.binding.setSurfaceSize(null));
        final calls = <String>[];
        final client = MockClient((r) async {
          if (r.method == 'GET') {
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
          calls.add(r.url.path);
          if (r.url.path == '/routes/calculate') {
            return reply({'detail': 'No suitable route found'}, 404);
          }
          return reply(payload());
        });
        await t.pumpWidget(
          MaterialApp(
            home: PilotPage(
              transport: client,
              showTiles: false,
              sharedMobility: 'wheelchair',
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(key('estimateRoute'), findsNothing);
        await tap(t, key('from'));
        await tap(t, find.text('Car park · northwest corner'));
        await tap(t, key('to'));
        await tap(t, find.text('Car park · south bend middle'));
        await tap(t, key('calculate'));
        expect(calls, ['/routes/calculate']);
        expect(find.textContaining('No suitable route found'), findsOneWidget);
        await tap(t, key('estimateRoute'));
        await tap(t, find.text('Cancel'));
        expect(calls.length, 1);
        await tap(t, key('estimateRoute'));
        await tap(t, key('confirmEstimate'));
        expect(calls, ['/routes/calculate', '/routes/estimated']);
        expect(find.text('Estimated route'), findsOneWidget);
        expect(key('routeWatch'), findsNothing);
        expect(key('campusNext'), findsNothing);
        expect(find.text('66.19 m'), findsOneWidget);
        await tap(t, key('estimate-shortest'));
        expect(find.text('64.31 m'), findsOneWidget);
        expect(key('routeWatch'), findsNothing);
        await tap(t, key('standard'));
        expect(find.text('Estimated route'), findsNothing);
        expect(key('calculate'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }
}
