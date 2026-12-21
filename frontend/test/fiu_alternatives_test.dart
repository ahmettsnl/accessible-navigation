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
  test('Compare uses the same profile and temporary preferences', () async {
    final api = PilotApi(
      MockClient((request) async {
        expect(request.url.path, '/routes/alternatives');
        expect(request.method, 'POST');
        expect(jsonDecode(request.body), {
          'start_node_id': 81,
          'end_node_id': 95,
          'profile': 'standard',
          'preferences': {'avoid_stairs': true},
        });
        return reply(options);
      }),
    );
    final result = await api.alternatives(
      points,
      81,
      95,
      'standard',
      preferences: const RoutePreferences(avoidStairs: true),
    );
    expect(result.map((r) => r.label), ['Recommended', 'Alternative']);
    expect(result.first.journey.warnings, isEmpty);
    expect(result.last.journey.warnings, ['Narrow passage']);
  });

  test('One permitted path is not duplicated', () async {
    final api = PilotApi(MockClient((_) async => reply([options.first])));
    expect(await api.alternatives(points, 81, 95, 'standard'), hasLength(1));
  });

  test(
    'Reject duplicates, unknown points, wrong profiles and cycles',
    () async {
      for (final route in [
        primary,
        {
          ...other,
          'node_ids': [81, 999, 95],
        },
        {...other, 'profile': 'wheelchair'},
        {
          ...other,
          'node_ids': [81, 92, 81, 95],
        },
      ]) {
        final api = PilotApi(
          MockClient(
            (_) async => reply([
              options.first,
              {'kind': 'alternative', 'route': route},
            ]),
          ),
        );
        await expectLater(
          api.alternatives(points, 81, 95, 'standard'),
          throwsA(isA<PilotError>()),
        );
      }
    },
  );

  test('No retry under a less restrictive profile', () async {
    var count = 0;
    final api = PilotApi(
      MockClient((r) async {
        count++;
        expect(jsonDecode(r.body)['profile'], 'wheelchair');
        return reply({'detail': 'No suitable route found'}, 404);
      }),
    );
    await expectLater(
      api.alternatives(points, 81, 95, 'wheelchair'),
      throwsA(isA<PilotError>()),
    );
    expect(count, 1);
  });

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('Switch route and warnings at ${size.width}', (t) async {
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
      await tap(key('choice-recommended'));
      expect(find.text('125.0 m'), findsOneWidget);
      expect(find.text('Narrow passage'), findsNothing);
      expect(calls, 2);
      await tap(key('routePreferences'));
      await tap(key('avoidStairs'));
      await tap(key('applyPreferences'));
      expect(key('choice-recommended'), findsNothing);
      expect(find.text('125.0 m'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
