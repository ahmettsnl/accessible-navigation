import 'dart:convert';

import 'package:accessible_navigation/fiu_campus/main.dart' as campus;
import 'package:accessible_navigation/fiu_pilot/campus_location.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

const _nodes = [
  {
    'id': 81,
    'area_id': 36,
    'is_active': true,
    'latitude': 35.3294139,
    'longitude': 33.3610304,
  },
  {
    'id': 95,
    'area_id': 36,
    'is_active': true,
    'latitude': 35.3294677,
    'longitude': 33.3619863,
  },
];

Finder _key(String name) => find.byKey(ValueKey(name));

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

class _Scenario {
  int reads = 0;
  final requests = <http.Request>[];
  String sample = 'ok';

  Future<void> start(WidgetTester t, Size size) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final client = MockClient((req) async {
      if (req.method == 'GET') {
        return http.Response(jsonEncode(_nodes), 200);
      }
      requests.add(req);
      return http.Response(
        jsonEncode({
          'start_node': {'node_id': 81, 'distance': 0.0},
          'end_node': {'node_id': 95, 'distance': 0.0},
          'route': {
            'profile': 'standard',
            'node_ids': [81, 95],
            'total_distance': 125,
            'warnings': [],
          },
        }),
        200,
      );
    });
    addTearDown(client.close);
    await t.pumpWidget(
      MaterialApp(
        home: campus.PilotPage(
          showTiles: false,
          transport: client,
          locationReader: () async {
            reads++;
            if (sample == 'denied') {
              throw const LocationProblem('Permission denied');
            }
            final now = DateTime.now();
            return CampusFix(
              sample == 'far'
                  ? 35.35
                  : reads == 1
                  ? 35.3294239
                  : 35.3294139,
              33.3610304,
              sample == 'coarse' ? 100 : 6,
              sample == 'old' ? now.subtract(const Duration(minutes: 2)) : now,
            );
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(reads, 0);
  }
}

void main() {
  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets(
      'GPS first, destination next, explicit submit at ${size.width}',
      (t) async {
        final s = _Scenario();
        await s.start(t, size);
        await _tap(t, _key('calculate'));
        expect(s.reads, 0);
        await _tap(t, _key('chooseGpsStart'));
        expect(find.text('My location'), findsOneWidget);
        expect(s.reads, 1);
        expect(s.requests, isEmpty);
        await _tap(t, _key('calculate'));
        await _tap(t, find.text('East road · south end'));
        expect(find.text('My location'), findsOneWidget);
        expect(s.requests, isEmpty);
        await _tap(t, _key('calculate'));
        expect(s.reads, 2);
        final post = s.requests.single;
        expect(post.url.path, '/navigation/calculate-route');
        expect(jsonDecode(post.body)['start_latitude'], 35.3294139);
        expect(jsonDecode(post.body)['end_longitude'], 33.3619863);
        expect(find.text('125.0 m'), findsOneWidget);
        expect(find.textContaining('not routed or verified'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }

  for (final sample in ['far', 'coarse', 'old', 'denied']) {
    testWidgets(
      'GPS choice rejected locally for $sample, manual start still works',
      (t) async {
        final s = _Scenario()..sample = sample;
        await s.start(t, const Size(390, 844));
        await _tap(t, _key('from'));
        await _tap(t, _key('chooseGpsStart'));
        expect(s.reads, 1);
        expect(find.text('My location'), findsNothing);
        expect(s.requests, isEmpty);
        await _tap(t, _key('from'));
        await _tap(t, find.text('West road · south end'));
        expect(
          find.descendant(
            of: _key('from'),
            matching: find.text('West road · south end'),
          ),
          findsOneWidget,
        );
        expect(s.reads, 1);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Expired preview stores no coordinates and reset clears GPS mode',
    (t) async {
      final s = _Scenario();
      await s.start(t, const Size(390, 844));
      await _tap(t, _key('routeFromLocation'));
      expect(find.text('My location'), findsOneWidget);
      await t.pump(const Duration(seconds: 61));
      await t.pumpAndSettle();
      expect(_key('positionPreview'), findsNothing);
      expect(find.text('My location'), findsOneWidget);
      await _tap(t, _key('clearCampusPoints'));
      expect(find.text('My location'), findsNothing);
      expect(s.reads, 1);
      expect(s.requests, isEmpty);
    },
  );

  testWidgets(
    'Choosing GPS with B set still waits for submit and validates again',
    (t) async {
      final s = _Scenario();
      await s.start(t, const Size(390, 844));
      await _tap(t, _key('to'));
      await _tap(t, find.text('East road · south end'));
      await _tap(t, _key('from'));
      await _tap(t, _key('chooseGpsStart'));
      expect(s.reads, 1);
      expect(s.requests, isEmpty);
      s.sample = 'coarse';
      await _tap(t, _key('calculate'));
      expect(s.reads, 2);
      expect(s.requests, isEmpty);
      expect(find.textContaining('Too imprecise'), findsOneWidget);
      await _tap(t, _key('backToCampus'));
      await _tap(t, _key('from'));
      await _tap(t, find.text('West road · south end'));
      expect(find.text('My location'), findsNothing);
      expect(s.requests, isEmpty);
    },
  );
}
