import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

// ignore: avoid_relative_lib_imports
import '../lib/fiu_campus/main.dart' as app;
// ignore: avoid_relative_lib_imports
import '../lib/fiu_campus/places.dart';
// ignore: avoid_relative_lib_imports
import '../lib/fiu_pilot/api.dart';

void main() {
  test('Location name survives ID changes', () {
    for (final id in [102, 52]) {
      final pt = StopPoint(id, '', const LatLng(35.3294139, 33.3610304));
      expect(pointName(pt), 'West road · south end');
    }
  });

  test('Unknown coordinates keep their label', () {
    const pt = StopPoint(5, 'Example', LatLng(35.0, 33.0));
    expect(pointName(pt), pt.label);
  });

  test('Turkish search normalization', () {
    expect(searchable('  DOĞU YOLU '), 'dogu yolu');
    expect(searchable('BİNA BATISI'), 'bina batisi');
  });

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('Search, layers and profile switch • ${size.width}', (t) async {
      await t.binding.setSurfaceSize(size);
      addTearDown(() => t.binding.setSurfaceSize(null));
      var calls = 0;
      final fake = MockClient((req) async {
        if (req.method == 'GET') {
          return http.Response(
            jsonEncode([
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
            ]),
            200,
          );
        }
        calls++;
        final data = jsonDecode(req.body);
        expect(data['start_node_id'], 81);
        expect(data['end_node_id'], 95);
        if (data['profile'] == 'standard') {
          return http.Response(
            '{"node_ids":[81,95],"total_distance":125,"warnings":[]}',
            200,
          );
        }
        expect(data['profile'], 'wheelchair');
        return http.Response('{"detail":"No suitable route found"}', 404);
      });
      await t.pumpWidget(
        MaterialApp(home: app.PilotPage(transport: fake, showTiles: false)),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.byKey(const ValueKey('from')));
      await t.enterText(find.byType(TextField), 'bati');
      await t.pumpAndSettle();
      await tap(find.text('West road · south end'));
      await tap(find.byKey(const ValueKey('to')));
      await tap(find.text('East road · south end'));
      final submit = find.byKey(const ValueKey('calculate'));
      await tap(submit);
      expect(find.text('125.0 m'), findsOneWidget);
      await tap(find.text('ArchiMap'));
      expect(find.text('125.0 m'), findsOneWidget);
      await tap(find.byKey(const ValueKey('wheelchair')));
      expect(find.text('125.0 m'), findsNothing);
      await tap(submit);
      expect(find.textContaining('No suitable route found'), findsOneWidget);
      expect(calls, 2);
      expect(t.takeException(), isNull);
    });
  }
}
