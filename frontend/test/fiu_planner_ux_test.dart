import 'dart:convert';

import 'package:accessible_navigation/fiu_campus/main.dart' as campus;
import 'package:accessible_navigation/fiu_pilot/campus_location.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

const _stops = [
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
  {
    'id': 92,
    'area_id': 36,
    'is_active': true,
    'latitude': 35.330284,
    'longitude': 33.3613907,
  },
];
const _response = {
  'profile': 'standard',
  'node_ids': [81, 95],
  'total_distance': 125,
  'warnings': [
    {'message': 'Test warning'},
  ],
};

Finder _key(String id) => find.byKey(ValueKey(id));

Future<void> _tap(WidgetTester t, String id) async {
  final f = _key(id);
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

class _Demo {
  int reads = 0;
  int posts = 0;
  Future<void> start(
    WidgetTester t,
    Size size, {
    double lat = 35.3294139,
    double accuracy = 6,
    double scale = 1,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final client = MockClient((request) async {
      if (request.method == 'GET') {
        return http.Response(jsonEncode(_stops), 200);
      }
      posts++;
      if (request.url.path == '/navigation/calculate-route') {
        return http.Response(
          jsonEncode({
            'start_node': {'node_id': 81, 'distance': 0},
            'end_node': {'node_id': 95, 'distance': 0},
            'route': _response,
          }),
          200,
        );
      }
      return http.Response(jsonEncode(_response), 200);
    });
    addTearDown(client.close);
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: campus.PilotPage(
          transport: client,
          showTiles: false,
          locationReader: () async {
            reads++;
            return CampusFix(lat, 33.3610304, accuracy, DateTime.now());
          },
        ),
      ),
    );
    await t.pumpAndSettle();
  }
}

void main() {
  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets(
      'Edit a manual preview without a second request at ${size.width}',
      (t) async {
        final demo = _Demo();
        await demo.start(t, size);
        await _tap(t, 'from');
        await _tap(t, 'campusPlace-81');
        await _tap(t, 'to');
        await _tap(t, 'campusPlace-95');
        await _tap(t, 'calculate');
        expect(find.text('125.0 m'), findsOneWidget);
        expect(find.text('Test warning'), findsOneWidget);
        expect(_key('calculate'), findsNothing);
        expect(_key('from'), findsNothing);
        expect(_key('campusPreviewProgress'), findsOneWidget);
        expect(_key('compareRoutes'), findsOneWidget);
        await _tap(t, 'campusNext');
        expect(find.text('Directions · 2 of 2'), findsOneWidget);
        await _tap(t, 'editCampusRoute');
        expect(find.text('125.0 m'), findsNothing);
        expect(_key('calculate'), findsOneWidget);
        expect(
          find.descendant(
            of: _key('from'),
            matching: find.text('West road · south end'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: _key('to'),
            matching: find.text('East road · south end'),
          ),
          findsOneWidget,
        );
        expect(demo.reads, 0);
        expect(demo.posts, 1);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Outside network shows straight-line distance without making a route',
    (t) async {
      final demo = _Demo();
      await demo.start(t, const Size(390, 844), lat: 35.32880);
      await _tap(t, 'routeFromLocation');
      expect(find.text('Outside the route network'), findsOneWidget);
      expect(
        find.textContaining('No campus point within 50 m'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Nearest mapped point: West road'),
        findsOneWidget,
      );
      expect(find.textContaining('straight line'), findsOneWidget);
      expect(find.text('My location'), findsNothing);
      expect(demo.posts, 0);
      await _tap(t, 'backToCampus');
      expect(_key('gpsStatusCard'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Weak GPS cannot identify a suggested campus start', (t) async {
    final demo = _Demo();
    await demo.start(t, const Size(390, 844), accuracy: 125);
    await _tap(t, 'routeFromLocation');
    expect(find.text('GPS accuracy is too low'), findsOneWidget);
    expect(find.textContaining('Nearest mapped point'), findsNothing);
    expect(demo.posts, 0);
    await _tap(t, 'backToCampus');
  });

  testWidgets(
    'Edit restores GPS intent and destination without another lookup',
    (t) async {
      final demo = _Demo();
      await demo.start(t, const Size(390, 844));
      await _tap(t, 'routeFromLocation');
      await _tap(t, 'to');
      await _tap(t, 'campusPlace-95');
      await _tap(t, 'calculate');
      expect(find.textContaining('not routed or verified'), findsOneWidget);
      await _tap(t, 'editCampusRoute');
      expect(find.text('My location'), findsOneWidget);
      expect(find.text('Route from my location'), findsOneWidget);
      expect(demo.reads, 2);
      expect(demo.posts, 1);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Compact place search works at larger text size without reading GPS',
    (t) async {
      final demo = _Demo();
      await demo.start(t, const Size(360, 740), scale: 1.35);
      await _tap(t, 'from');
      expect(_key('chooseGpsStart'), findsOneWidget);
      await t.enterText(_key('campusPlaceSearch'), '#95');
      await t.pumpAndSettle();
      expect(_key('chooseGpsStart'), findsNothing);
      expect(_key('campusPlace-81'), findsNothing);
      await _tap(t, 'campusPlace-95');
      expect(demo.reads, 0);
      expect(demo.posts, 0);
      expect(t.takeException(), isNull);
    },
  );
}
