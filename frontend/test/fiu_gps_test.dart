import 'dart:convert';

import 'package:accessible_navigation/fiu_campus/main.dart' as campus;
import 'package:accessible_navigation/fiu_pilot/api.dart';
import 'package:accessible_navigation/fiu_pilot/campus_location.dart';
import 'package:accessible_navigation/fiu_pilot/route_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

const points = {
  81: StopPoint(81, 'West', LatLng(35.3294139, 33.3610304)),
  95: StopPoint(95, 'East', LatLng(35.3294677, 33.3619863)),
};
const payload = {
  'start_node': {'node_id': 81, 'distance': 0.0},
  'end_node': {'node_id': 95, 'distance': 0.0},
  'route': {
    'profile': 'standard',
    'node_ids': [81, 95],
    'total_distance': 125,
    'warnings': [
      {'message': 'Demo warning'},
    ],
  },
};
CampusFix fix() => CampusFix(35.3294139, 33.3610304, 5, DateTime.now());
http.Response reply(Object data, [int code = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(data)), code);

void main() {
  test(
    'One GPS request with the selected profile, destination and filters',
    () async {
      var count = 0;
      final api = PilotApi(
        MockClient((r) async {
          count++;
          expect(r.method, 'POST');
          expect(r.url.path, '/navigation/calculate-route');
          expect(jsonDecode(r.body), {
            'area_id': 36,
            'start_latitude': 35.3294139,
            'start_longitude': 33.3610304,
            'end_latitude': 35.3294677,
            'end_longitude': 33.3619863,
            'profile': 'standard',
            'max_distance': 50,
            'preferences': {'avoid_stairs': true},
          });
          return reply(payload);
        }),
      );
      final result = await api.routeFromFix(
        points,
        fix(),
        95,
        'standard',
        preferences: const RoutePreferences(avoidStairs: true),
      );
      expect(result.gap, 0);
      expect(result.journey.warnings, ['Demo warning']);
      expect(count, 1);
    },
  );

  test(
    'Invalid, inaccurate, old and distant locations stay on the device',
    () async {
      var calls = 0;
      final api = PilotApi(
        MockClient((r) async {
          calls++;
          return reply(payload);
        }),
      );
      final now = DateTime.now();
      for (final sample in [
        CampusFix(double.nan, 33, 1, now),
        CampusFix(35.3294139, 33.3610304, 120, now),
        CampusFix(
          35.3294139,
          33.3610304,
          1,
          now.subtract(const Duration(minutes: 3)),
        ),
        CampusFix(35.30, 33.31, 5, now),
      ]) {
        await expectLater(
          api.routeFromFix(points, sample, 95, 'standard'),
          throwsA(anyOf(isA<PilotError>(), isA<LocationProblem>())),
        );
      }
      expect(calls, 0);
    },
  );

  test('Do not send coordinates to a non-local HTTP server', () async {
    var count = 0;
    final api = PilotApi(
      MockClient((r) async {
        count++;
        return reply(payload);
      }),
      base: 'http://example.invalid',
    );
    await expectLater(
      api.routeFromFix(points, fix(), 95, 'standard'),
      throwsA(isA<PilotError>()),
    );
    expect(count, 0);
  });

  test('A different destination, gap or profile is rejected', () async {
    for (final bad in [
      {
        ...payload,
        'end_node': {'node_id': 81},
      },
      {
        ...payload,
        'start_node': {'node_id': 81, 'distance': 42},
      },
      {
        ...payload,
        'route': {
          'node_ids': [81, 95],
          'profile': 'crutches',
          'total_distance': 125,
        },
      },
    ]) {
      final api = PilotApi(MockClient((r) async => reply(bad)));
      await expectLater(
        api.routeFromFix(points, fix(), 95, 'standard'),
        throwsA(isA<PilotError>()),
      );
    }
  });

  test('No profile fallback on a GPS failure', () async {
    var calls = 0;
    final api = PilotApi(
      MockClient((r) async {
        calls++;
        expect(jsonDecode(r.body)['profile'], 'wheelchair');
        return reply({'detail': 'No suitable nearby navigation node'}, 404);
      }),
    );
    await expectLater(
      api.routeFromFix(points, fix(), 95, 'wheelchair'),
      throwsA(isA<PilotError>()),
    );
    expect(calls, 1);
  });

  for (final denied in [false, true]) {
    testWidgets('Location is requested on tap only, denied = $denied', (
      t,
    ) async {
      await t.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      var reads = 0, calls = 0;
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
        return reply(payload);
      });
      await t.pumpWidget(
        MaterialApp(
          home: campus.PilotPage(
            transport: client,
            showTiles: false,
            locationReader: () async {
              reads++;
              if (denied) {
                throw const LocationProblem('Permission denied');
              }
              return fix();
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.byKey(const ValueKey('to')));
      await tap(find.text('East road · south end'));
      expect(reads, 0);
      await tap(find.byKey(const ValueKey('routeFromLocation')));
      expect(reads, 1);
      expect(calls, denied ? 0 : 1);
      if (denied) {
        expect(find.text('Permission denied'), findsOneWidget);
      } else {
        expect(find.text('125.0 m'), findsOneWidget);
        expect(find.text('Demo warning'), findsOneWidget);
        expect(find.textContaining('not routed or verified'), findsOneWidget);
        expect(find.byKey(const ValueKey('compareRoutes')), findsOneWidget);
      }
      expect(t.takeException(), isNull);
    });
  }
}
