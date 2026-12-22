import 'dart:convert';

import 'package:accessible_navigation/fiu_campus/main.dart' as campus;
import 'package:accessible_navigation/fiu_account/main.dart' as shell;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const stops = [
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

http.Response reply(Object value) =>
    http.Response.bytes(utf8.encode(jsonEncode(value)), 200);

Finder byId(String id) => find.byKey(ValueKey(id));

Future<void> hit(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'Campus markers stay in view when resizing with and without a route',
    (t) async {
      const desktop = Size(1280, 800);
      const phone = Size(440, 956);
      final view = t.view;
      addTearDown(view.resetPhysicalSize);
      addTearDown(view.resetDevicePixelRatio);
      view.devicePixelRatio = 1.0;
      view.physicalSize = desktop;
      var calculations = 0;
      final client = MockClient((request) async {
        if (request.method == 'GET') {
          return reply(stops);
        }
        calculations++;
        return reply({
          'node_ids': [81, 95],
          'profile': 'standard',
          'total_distance': 125,
          'warnings': [],
        });
      });
      addTearDown(client.close);
      await t.pumpWidget(
        MaterialApp(
          home: campus.PilotPage(transport: client, showTiles: false),
        ),
      );
      await t.pumpAndSettle();

      const west = 'West road · south end';
      const east = 'East road · south end';
      Rect checkMarkers() {
        final map = byId('campusMap');
        final bounds = t.getRect(map);
        for (final name in [west, east]) {
          final marker = find.descendant(
            of: map,
            matching: find.byTooltip(name),
          );
          expect(marker, findsOneWidget, reason: 'Missing marker $name');
          expect(
            bounds.deflate(16).contains(t.getCenter(marker)),
            isTrue,
            reason: 'Marker $name is outside the visible campus map.',
          );
        }
        return bounds;
      }

      final wideBounds = checkMarkers();
      view.physicalSize = phone;
      await t.pumpAndSettle();
      expect(checkMarkers().width, lessThan(wideBounds.width));
      expect(calculations, 0);

      view.physicalSize = desktop;
      await t.pumpAndSettle();
      await hit(t, byId('from'));
      await hit(t, find.text(west));
      await hit(t, byId('to'));
      await hit(t, find.text(east));
      await hit(t, byId('calculate'));
      expect(find.text('125.0 m'), findsOneWidget);
      view.physicalSize = phone;
      await t.pumpAndSettle();
      checkMarkers();
      expect(find.text('125.0 m'), findsOneWidget);
      expect(calculations, 1);
      expect(t.takeException(), isNull);
    },
  );

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('Expand and restore a route at ${size.width}', (t) async {
      await t.binding.setSurfaceSize(size);
      addTearDown(() => t.binding.setSurfaceSize(null));
      var calculations = 0;
      final client = MockClient((request) async {
        if (request.method == 'GET') {
          return reply(stops);
        }
        calculations++;
        return reply({
          'node_ids': [81, 95],
          'profile': 'standard',
          'total_distance': 125,
          'warnings': [
            {'message': 'Test obstacle'},
          ],
        });
      });
      await t.pumpWidget(
        MaterialApp(
          home: campus.PilotPage(transport: client, showTiles: false),
        ),
      );
      await t.pumpAndSettle();
      await hit(t, byId('from'));
      await hit(t, find.text('West road · south end'));
      await hit(t, byId('to'));
      await hit(t, find.text('East road · south end'));
      await hit(t, byId('calculate'));
      expect(find.text('125.0 m'), findsOneWidget);
      await hit(t, byId('expandCampusMap'));
      expect(byId('plannerSurface'), findsNothing);
      expect(find.textContaining('unverified'), findsOneWidget);
      await hit(t, byId('backToPlan'));
      expect(find.text('125.0 m'), findsOneWidget);
      expect(find.text('Test obstacle'), findsOneWidget);
      expect(byId('compareRoutes'), findsOneWidget);
      expect(calculations, 1);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets(
    'Keep the selected mobility profile across desktop and phone layouts',
    (t) async {
      // The shell reads MediaQuery. Keep view metrics and layout constraints in sync.
      const desktop = Size(1280, 800);
      const phone = Size(390, 844);
      final view = t.view;
      addTearDown(view.resetDevicePixelRatio);
      addTearDown(view.resetPhysicalSize);
      view.devicePixelRatio = 1.0;
      view.physicalSize = desktop;

      Size shellSize() => t
          .element(find.byType(shell.AccountShell))
          .getInheritedWidgetOfExactType<MediaQuery>()!
          .data
          .size;
      final selectedProfile = find.descendant(
        of: byId('crutches'),
        matching: find.byIcon(Icons.check_circle),
      );
      final client = MockClient((r) async {
        if (r.url.path == '/reports/public') {
          return reply([]);
        }
        return reply(stops);
      });
      await t.pumpWidget(
        MaterialApp(
          home: shell.AccountShell(
            mapClient: client,
            authClient: MockClient((request) async => reply({})),
            showTiles: false,
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        shellSize(),
        desktop,
        reason: 'The shell must see the desktop size.',
      );
      expect(byId('wideNavigation'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      await hit(t, byId('crutches'));
      expect(selectedProfile, findsOneWidget);
      view.physicalSize = phone;
      await t.pumpAndSettle();
      expect(shellSize(), phone, reason: 'The shell must see the phone size.');
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(byId('wideNavigation'), findsNothing);
      expect(selectedProfile, findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'On a compact screen the planner can scroll to the route action',
    (t) async {
      await t.binding.setSurfaceSize(const Size(350, 625));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final client = MockClient((r) async => reply(stops));
      await t.pumpWidget(
        MaterialApp(
          home: campus.PilotPage(transport: client, showTiles: false),
        ),
      );
      await t.pumpAndSettle();
      await t.ensureVisible(byId('calculate'));
      await t.pumpAndSettle();
      final button = t.getRect(byId('calculate'));
      final panel = t.getRect(byId('plannerSurface'));
      expect(button.top, greaterThanOrEqualTo(panel.top - 0.1));
      expect(button.bottom, lessThanOrEqualTo(panel.bottom + 0.1));
      expect(t.takeException(), isNull);
    },
  );
}
