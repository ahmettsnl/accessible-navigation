import 'dart:convert';
import 'package:accessible_navigation/fiu_account/main.dart' as account;
import 'package:accessible_navigation/fiu_indoor/data.dart';
import 'package:accessible_navigation/fiu_indoor/directions.dart';
import 'package:accessible_navigation/fiu_indoor/indoor.dart';
import 'package:accessible_navigation/fiu_indoor/route.dart';
import 'package:accessible_navigation/fiu_indoor/viewer.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Place room(String name) => places.singleWhere((p) => p.name == name);
Finder key(String s) => find.byKey(ValueKey(s));

Future<void> tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  final shop = room('Pastry Shop'), classroom = room('CR 129');
  test('Screen y increases down. Reversing a corner reverses the turn', () {
    const line = [Offset(0, 0), Offset(1, 0), Offset(4, 0), Offset(4, 10)];
    final a = room('CR 130'), b = room('CR 131');
    expect(indoorSteps(a, b, {a.floor: line}).map((s) => s.move), [
      Move.start,
      Move.right,
      Move.arrive,
    ]);
    expect(
      indoorSteps(b, a, {a.floor: line.reversed.toList()})[1].move,
      Move.left,
    );
  });
  test('Tiny jog at Pastry Shop is kept in the drawing, not the turn list', () {
    final path = preview(shop, classroom);
    final steps = indoorSteps(shop, classroom, path);
    expect(steps.first.segment, path[Level.ground]);
    expect(steps[1].move, Move.lift);
    expect(steps[2].move, Move.exit);
    expect(steps.last.move, Move.arrive);
    expect(steps.last.floor, Level.first);
    expect(steps.last.segment.single, classroom.at);
  });
  test('Do not invent a transfer between separated wings', () {
    final office = room('AS 138');
    for (final fewer in [true, false]) {
      final path = indoorPath(classroom, office, fewerTurns: fewer);
      expect(path, isEmpty);
      expect(indoorSteps(classroom, office, path), isEmpty);
    }
  });
  test('Office wing uses its own lift even with fewer turns', () {
    final a = room('AS 111'), b = room('Library');
    final path = indoorPath(a, b, fewerTurns: true);
    final steps = indoorSteps(a, b, path);
    expect(
      steps.singleWhere((s) => s.move == Move.lift).text,
      contains('Right wing lift'),
    );
    expect(path[a.floor]!.last, rightLift[a.floor]);
    expect(path[b.floor]!.first, rightLift[b.floor]);
  });
  test(
    'When a trip starts at a lift the instructions start with the transfer',
    () {
      final a = lift(Level.first), b = lift(Level.ground);
      final steps = indoorSteps(a, b, preview(a, b));
      expect(steps.map((s) => s.move), [Move.lift, Move.arrive]);
    },
  );
  test('Only real corridor edges are used for the low-turn preview', () {
    for (final a in [shop, classroom, room('AS 111'), room('Library')]) {
      for (final b in places) {
        final path = indoorPath(a, b, fewerTurns: true);
        expect(path.keys, orderedEquals(preview(a, b).keys));
        if (path.isEmpty) {
          continue;
        }
        expect(path[a.floor]!.first, a.at);
        expect(path[b.floor]!.last, b.at);
        for (final entry in path.entries) {
          final edges = corridors[entry.key]!;
          final points = entry.value;
          expect(points.toSet(), hasLength(points.length));
          for (var i = 1; i < points.length; i++) {
            final p = points[i - 1], q = points[i];
            expect(edges.contains((p, q)) || edges.contains((q, p)), isTrue);
          }
        }
      }
    }
  });
  for (final width in [390.0, 1200.0]) {
    testWidgets('Indoor preview and floor switching at $width', (t) async {
      await t.binding.setSurfaceSize(Size(width, 820));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(const MaterialApp(home: IndoorPage()));
      await t.pumpAndSettle();
      await tap(t, key('indoor-wheelchair'));
      expect(t.widget<SwitchListTile>(key('indoorFewerTurns')).value, isTrue);
      await tap(t, find.text('Example · Pastry Shop → CR 129'));
      expect(key('indoorDirections'), findsOneWidget);
      expect(
        t.widget<FloorViewer>(find.byType(FloorViewer)).floor,
        Level.ground,
      );
      await tap(t, key('indoorNext'));
      expect(find.textContaining('Take Central lift'), findsOneWidget);
      await tap(t, key('indoorNext'));
      expect(
        t.widget<FloorViewer>(find.byType(FloorViewer)).floor,
        Level.first,
      );
      await tap(t, key('indoorPrevious'));
      expect(
        t.widget<FloorViewer>(find.byType(FloorViewer)).floor,
        Level.ground,
      );
      await tap(t, find.byTooltip('Clear'));
      expect(key('indoorDirections'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('Campus and indoor previews share the active profile both ways', (
    t,
  ) async {
    final view = t.view;
    addTearDown(view.resetPhysicalSize);
    addTearDown(view.resetDevicePixelRatio);
    view.devicePixelRatio = 1;
    view.physicalSize = const Size(1280, 860);
    final client = MockClient(
      (r) async => http.Response(
        jsonEncode(
          r.url.path == '/nodes'
              ? [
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
                ]
              : [],
        ),
        200,
      ),
    );
    addTearDown(client.close);
    await t.pumpWidget(
      MaterialApp(
        home: account.AccountShell(mapClient: client, showTiles: false),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, key('wheelchair'));
    await tap(t, find.text('Indoors'));
    expect(
      find.descendant(
        of: key('indoor-wheelchair'),
        matching: find.byIcon(Icons.check_circle),
      ),
      findsOneWidget,
    );
    await tap(t, key('indoor-crutches'));
    await tap(t, find.text('Campus'));
    expect(
      find.descendant(
        of: key('crutches'),
        matching: find.byIcon(Icons.check_circle),
      ),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });
}
