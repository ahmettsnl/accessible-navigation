import 'dart:async';
import 'dart:convert';

import 'package:accessible_navigation/fiu_campus/main.dart' as campus;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:accessible_navigation/fiu_campus/route_distance.dart';
import 'package:accessible_navigation/fiu_campus/route_watch.dart';
import 'package:accessible_navigation/fiu_pilot/api.dart';
import 'package:accessible_navigation/fiu_pilot/campus_location.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

const _route = Journey(
  [
    StopPoint(1, 'Gate', LatLng(35, 33)),
    StopPoint(2, 'Library', LatLng(35.001, 33)),
  ],
  111,
  [],
);

Future<void> _tap(WidgetTester t, String title) async {
  final f = find.text(title);
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  expect(f.hitTestable(), findsOneWidget);
  await t.tap(f);
  await t.pumpAndSettle();
}

class _Scenario {
  final stream = StreamController<CampusFix>.broadcast();
  int starts = 0, posts = 0;
  bool nearby = true;

  Future<void> open(WidgetTester t) async {
    addTearDown(stream.close);
    await t.pumpWidget(
      MaterialApp(
        home: RouteWatchPage(
          route: _route,
          destination: 'Library',
          profile: 'Standard',
          readings: () {
            starts++;
            return stream.stream;
          },
          nearNetwork: (_) => nearby,
          recalculate: (fix) async {
            posts++;
            throw const PilotError('No suitable route.');
          },
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> deviate(WidgetTester t) async {
    await _tap(t, 'Start tracking');
    expect(starts, 1);
    final now = DateTime.now();
    stream.add(
      CampusFix(35.0005, 33.0004, 5, now.subtract(const Duration(seconds: 4))),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('possible deviation'), findsOneWidget);
    stream.add(CampusFix(35.0005, 33.0004, 5, now));
    await t.pumpAndSettle();
    expect(find.text('You may be off route'), findsOneWidget);
    expect(posts, 0);
  }
}

void main() {
  testWidgets('Notification shade keeps the same stream and deviation state', (
    t,
  ) async {
    final s = _Scenario();
    await s.open(t);
    await s.deviate(t);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
      await t.pumpAndSettle();
      expect(s.stream.hasListener, isTrue);
      expect(find.text('You may be off route'), findsOneWidget);
      expect(find.text('Stop tracking'), findsOneWidget);
      expect(s.starts, 1);
      expect(s.posts, 0);
    }
    await _tap(t, 'Stop tracking');
    expect(s.stream.hasListener, isFalse);
  });

  testWidgets(
    'Starting during focus loss still stops when hidden and stays stopped',
    (t) async {
      final s = _Scenario();
      await s.open(t);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await _tap(t, 'Start tracking');
      expect(s.stream.hasListener, isTrue);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await t.pumpAndSettle();
      expect(s.stream.hasListener, isFalse);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(find.text('Start tracking'), findsOneWidget);
      expect(s.stream.hasListener, isFalse);
      expect(s.starts, 1);
    },
  );
  test('Distance uses the segment interior, repeated points and both ends', () {
    final shape = RouteShape(const [
      (lat: 35.0, lon: 33.0),
      (lat: 35.0, lon: 33.0),
      (lat: 35.001, lon: 33.0),
    ]);
    expect(shape.distance((x: 4, y: 55)), closeTo(4, 0.01));
    expect(shape.distance((x: 3, y: -4)), closeTo(5, 0.01));
    expect(shape.distance((x: 0, y: 121.2)), closeTo(10, 0.1));
    expect(shape.distance(shape.samples()[2]), closeTo(36, 0.01));
  });

  test(
    'A single spike, stale, coarse or duplicate reading cannot trigger an alert',
    () {
      final signal = RouteSignal();
      final now = DateTime.utc(2026);
      WatchStatus? read(int seconds, double gap, {double accuracy = 5}) =>
          signal.update(
            distance: gap,
            toEnd: 100,
            accuracy: accuracy,
            stamp: now.add(Duration(seconds: seconds)),
            now: now,
          );
      expect(read(-40, 42), WatchStatus.uncertain);
      expect(read(-17, 36), WatchStatus.checking);
      expect(read(-17, 36), isNull);
      expect(read(-16, 36), WatchStatus.checking);
      expect(read(-14, 36, accuracy: 29), WatchStatus.uncertain);
      expect(read(-11, 34), WatchStatus.checking);
      expect(read(-9, 13), WatchStatus.close);
      expect(read(-7, 36), WatchStatus.checking);
      expect(read(-4, 36), WatchStatus.away);
      expect(read(-2, 12), WatchStatus.away);
      expect(read(0, 6), WatchStatus.close);
    },
  );

  testWidgets('Demo works on a narrow phone without GPS or API requests', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final s = _Scenario();
    await s.open(t);
    await _tap(t, 'Try demo without GPS');
    await _tap(t, 'Next sample');
    await _tap(t, 'Next sample');
    expect(find.text('You may be off route'), findsOneWidget);
    expect(find.text('Recalculate route'), findsNothing);
    await _tap(t, 'Next sample');
    await _tap(t, 'Next sample');
    expect(find.text('Near the destination'), findsOneWidget);
    await _tap(t, 'End demo');
    expect(s.starts, 0);
    expect(s.posts, 0);
  });

  testWidgets(
    'Only an explicit request sends a reading and failure keeps the plan',
    (t) async {
      final s = _Scenario();
      await s.open(t);
      await s.deviate(t);
      await _tap(t, 'Recalculate route');
      expect(s.posts, 1);
      expect(find.textContaining('previous route was kept'), findsOneWidget);
      expect(s.stream.hasListener, isFalse);
    },
  );

  testWidgets(
    'Outside the network no server action is offered and stopping cancels GPS',
    (t) async {
      final s = _Scenario()..nearby = false;
      await s.open(t);
      await s.deviate(t);
      expect(find.text('Recalculate route'), findsNothing);
      expect(find.textContaining('No campus point'), findsOneWidget);
      await _tap(t, 'Stop tracking');
      expect(s.stream.hasListener, isFalse);
      expect(s.posts, 0);
    },
  );

  testWidgets(
    'Expired fixes remove the action and backgrounding stops the subscription',
    (t) async {
      final s = _Scenario();
      await s.open(t);
      await s.deviate(t);
      await t.pump(const Duration(seconds: 21));
      expect(find.text('Recalculate route'), findsNothing);
      expect(find.textContaining('GPS uncertain'), findsOneWidget);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pumpAndSettle();
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(s.stream.hasListener, isFalse);
      expect(find.text('Start tracking'), findsOneWidget);
      expect(s.posts, 0);
    },
  );
  testWidgets(
    'Planner keeps wheelchair and destination on an approved recalculation',
    (t) async {
      await t.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      const nodes = [
        (81, 35.3294139, 33.3610304),
        (92, 35.330284, 33.3613907),
        (95, 35.3294677, 33.3619863),
      ];
      final requests = <Map<String, dynamic>>[];
      final stream = StreamController<CampusFix>.broadcast();
      addTearDown(stream.close);
      final client = MockClient((req) async {
        if (req.method == 'GET') {
          return http.Response(
            jsonEncode([
              for (final p in nodes)
                {
                  'id': p.$1,
                  'area_id': 36,
                  'is_active': true,
                  'latitude': p.$2,
                  'longitude': p.$3,
                },
            ]),
            200,
          );
        }
        requests.add(jsonDecode(req.body) as Map<String, dynamic>);
        final gps = req.url.path == '/navigation/calculate-route';
        final route = {
          'profile': 'wheelchair',
          'node_ids': [gps ? 92 : 81, 95],
          'total_distance': gps ? 107 : 125,
          'warnings': [],
        };
        return http.Response(
          jsonEncode(
            gps
                ? {
                    'start_node': {'node_id': 92, 'distance': 0},
                    'end_node': {'node_id': 95, 'distance': 0},
                    'route': route,
                  }
                : route,
          ),
          200,
        );
      });
      addTearDown(client.close);
      await t.pumpWidget(
        MaterialApp(
          home: campus.PilotPage(
            transport: client,
            showTiles: false,
            accountProfile: 'wheelchair',
            watchReadings: () => stream.stream,
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tapKey(String key) async {
        final f = find.byKey(ValueKey(key));
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tapKey('from');
      await _tap(t, 'West road · south end');
      await tapKey('to');
      await _tap(t, 'East road · south end');
      await tapKey('calculate');
      await tapKey('routeWatch');
      expect(stream.hasListener, isFalse);
      await _tap(t, 'Start tracking');
      final stamp = DateTime.now();
      for (final offset in [4, 0]) {
        stream.add(
          CampusFix(
            nodes[1].$2,
            nodes[1].$3,
            5,
            stamp.subtract(Duration(seconds: offset)),
          ),
        );
        await t.pumpAndSettle();
      }
      expect(requests, hasLength(1));
      await _tap(t, 'Recalculate route');
      expect(stream.hasListener, isFalse);
      expect(requests, hasLength(2));
      expect(requests.last['profile'], 'wheelchair');
      expect(requests.last['end_latitude'], nodes.last.$2);
      expect(requests.last['end_longitude'], nodes.last.$3);
      expect(find.text('107.0 m'), findsOneWidget);
      expect(find.textContaining('gap is not routed'), findsOneWidget);
    },
  );
}
