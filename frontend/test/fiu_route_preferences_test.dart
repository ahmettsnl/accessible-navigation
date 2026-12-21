import 'dart:convert';

import 'package:accessible_navigation/fiu_campus/main.dart' as campus;
import 'package:accessible_navigation/fiu_pilot/api.dart';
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
const success = {
  'node_ids': [81, 95],
  'total_distance': 125,
  'warnings': [],
};
const all = RoutePreferences(
  avoidStairs: true,
  avoidSteepSlopes: true,
  avoidRoughSurfaces: true,
  maxSlope: 5,
  minWidth: 1.2,
);
http.Response reply(Object data, [int code = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(data)), code);

void main() {
  test('Empty preferences preserve the original request', () async {
    final api = PilotApi(
      MockClient((request) async {
        expect(jsonDecode(request.body), {
          'start_node_id': 81,
          'end_node_id': 95,
          'profile': 'standard',
        });
        return reply(success);
      }),
    );
    await api.calculate(points, 81, 95, 'standard');
  });

  test(
    'The five keys match the documented backend request for guests',
    () async {
      final api = PilotApi(
        MockClient((request) async {
          expect(request.url.path, '/routes/calculate');
          expect(request.method, 'POST');
          expect(request.headers['authorization'], isNull);
          expect(jsonDecode(request.body), {
            'start_node_id': 81,
            'end_node_id': 95,
            'profile': 'wheelchair',
            'preferences': {
              'avoid_stairs': true,
              'avoid_steep_slopes': true,
              'avoid_rough_surfaces': true,
              'max_slope': 5,
              'min_width': 1.2,
            },
          });
          return reply(success);
        }),
      );
      await api.calculate(points, 81, 95, 'wheelchair', preferences: all);
    },
  );

  test('Unchecked constraints and absent limits stay omitted', () {
    const single = RoutePreferences(avoidStairs: true);
    expect(single.toJson(), {'avoid_stairs': true});
    expect(const RoutePreferences(maxSlope: 0).toJson(), {'max_slope': 0});
  });

  test('Optional fields accept comma or dot decimals', () {
    expect(RoutePreferences.parseLimit('  ', slope: true), isNull);
    expect(RoutePreferences.parseLimit(' 1,20 ', slope: false), 1.2);
    expect(RoutePreferences.parseLimit('1.2', slope: false), 1.2);
    expect(RoutePreferences.parseLimit('0', slope: true), 0);
  });

  test('Malformed numbers, negative limits and zero width are rejected', () {
    for (final raw in ['x', '1.2.3', '-1', 'NaN', 'Infinity', '5%', '1e2']) {
      expect(
        () => RoutePreferences.parseLimit(raw, slope: true),
        throwsFormatException,
      );
    }
    expect(
      () => RoutePreferences.parseLimit('0', slope: false),
      throwsFormatException,
    );
  });

  test('Invalid limits never reach the network', () async {
    var calls = 0;
    final api = PilotApi(
      MockClient((request) async {
        calls++;
        return reply(success);
      }),
    );
    for (final p in [
      const RoutePreferences(minWidth: 0),
      const RoutePreferences(maxSlope: -1),
      const RoutePreferences(minWidth: double.infinity),
    ]) {
      await expectLater(
        api.calculate(points, 81, 95, 'crutches', preferences: p),
        throwsA(isA<PilotError>()),
      );
    }
    expect(calls, 0);
  });

  for (final code in [404, 422]) {
    test(
      'HTTP $code keeps the chosen profile and never retries without filters',
      () async {
        var calls = 0;
        final api = PilotApi(
          MockClient((request) async {
            calls++;
            expect(jsonDecode(request.body)['profile'], 'limited_mobility');
            expect(jsonDecode(request.body)['preferences'], all.toJson());
            return reply({
              'detail': code == 404 ? 'No suitable route found' : 'Invalid',
            }, code);
          }),
        );
        await expectLater(
          api.calculate(points, 81, 95, 'limited_mobility', preferences: all),
          throwsA(
            isA<PilotError>().having(
              (e) => e.message,
              'message',
              contains(code == 404 ? 'No suitable route found' : '422'),
            ),
          ),
        );
        expect(calls, 1);
      },
    );
  }

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('Apply, cancel, reset and recalculate at ${size.width}', (
      t,
    ) async {
      await t.binding.setSurfaceSize(size);
      addTearDown(() => t.binding.setSurfaceSize(null));
      final requests = <Map<String, dynamic>>[];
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
        requests.add(jsonDecode(req.body) as Map<String, dynamic>);
        return reply(success);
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
      expect(find.text('125.0 m'), findsOneWidget);
      await tap(key('routePreferences'));
      await tap(key('avoidStairs'));
      await tap(key('cancelPreferences'));
      expect(find.text('125.0 m'), findsOneWidget);
      await tap(key('routePreferences'));
      await tap(key('avoidStairs'));
      await t.enterText(key('minWidth'), '0');
      await tap(key('applyPreferences'));
      expect(find.textContaining('Enter a width above 0'), findsOneWidget);
      await t.enterText(key('minWidth'), '1,2');
      await tap(key('applyPreferences'));
      expect(find.text('125.0 m'), findsNothing);
      await tap(key('calculate'));
      expect(requests.last['preferences'], {
        'avoid_stairs': true,
        'min_width': 1.2,
      });
      await tap(key('routePreferences'));
      await tap(key('resetPreferences'));
      await tap(key('applyPreferences'));
      expect(find.text('Profile defaults'), findsOneWidget);
      await tap(key('calculate'));
      expect(requests.length, 3);
      expect(requests.last.containsKey('preferences'), isFalse);
      expect(t.takeException(), isNull);
    });
  }
}
