import 'dart:convert';

import 'package:accessible_navigation/fiu_campus/main.dart' as campus;
import 'package:accessible_navigation/fiu_pilot/campus_location.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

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
];

Future<void> _tap(WidgetTester t, String key) async {
  final target = find.byKey(ValueKey(key));
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  test('50 m is accepted, a coarser fix is display only', () {
    final now = DateTime.now();
    CampusFix(35, 33, 50, now).validate();
    final coarse = CampusFix(35, 33, 51, now);
    coarse.validateReading();
    expect(coarse.validate, throwsA(isA<LocationProblem>()));
  });

  test('Invalid and stale positions cannot be displayed', () {
    final now = DateTime.now();
    for (final fix in [
      CampusFix(double.nan, 33, 4, now),
      CampusFix(35, 181, 4, now),
      CampusFix(35, 33, 0, now),
      CampusFix(35, 33, 4, now.subtract(const Duration(minutes: 2))),
    ]) {
      expect(fix.validateReading, throwsA(isA<LocationProblem>()));
    }
  });

  for (final scenario in ['nearby', 'coarse', 'outside', 'denied', 'stale']) {
    testWidgets('Location preview: $scenario', (t) async {
      await t.binding.setSurfaceSize(
        scenario == 'nearby' ? const Size(390, 844) : const Size(1280, 800),
      );
      addTearDown(() => t.binding.setSurfaceSize(null));
      var reads = 0;
      final requests = <String>[];
      final client = MockClient((r) async {
        requests.add('${r.method} ${r.url.path}');
        return http.Response(jsonEncode(_stops), 200);
      });
      addTearDown(client.close);
      await t.pumpWidget(
        MaterialApp(
          home: campus.PilotPage(
            transport: client,
            showTiles: false,
            locationReader: () async {
              reads++;
              if (scenario == 'denied') {
                throw const LocationProblem('Permission denied');
              }
              final now = DateTime.now();
              return CampusFix(
                scenario == 'outside' ? 35.35 : 35.3294139,
                33.3610304,
                scenario == 'coarse' ? 175 : 8,
                scenario == 'stale'
                    ? now.subtract(const Duration(minutes: 2))
                    : now,
              );
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(reads, 0);
      expect(find.text('Show my location'), findsOneWidget);
      if (scenario == 'coarse' || scenario == 'outside') {
        await _tap(t, 'to');
        final target = find.text('East road · south end');
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pumpAndSettle();
        expect(find.text('Route from my location'), findsOneWidget);
      }
      await _tap(t, 'routeFromLocation');
      expect(reads, 1);
      expect(requests, ['GET /nodes']);
      final dot = find.byKey(const ValueKey('positionPreview'));
      if (scenario == 'denied' || scenario == 'stale') {
        expect(dot, findsNothing);
        expect(
          find.textContaining(
            scenario == 'denied' ? 'Permission denied' : 'out of date',
          ),
          findsOneWidget,
        );
      } else {
        expect(dot, findsOneWidget);
        final message = switch (scenario) {
          'outside' => 'No campus point within 50 m',
          'coarse' => '±175 m',
          _ => '±8 m',
        };
        expect(find.textContaining(message), findsOneWidget);
        if (scenario == 'nearby') {
          await t.pump(const Duration(seconds: 61));
          await t.pumpAndSettle();
        } else {
          await _tap(t, 'backToCampus');
        }
        expect(dot, findsNothing);
      }
      expect(t.takeException(), isNull);
    });
  }
}
