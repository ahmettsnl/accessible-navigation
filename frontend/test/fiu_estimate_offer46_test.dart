import 'dart:convert';
import 'package:accessible_navigation/fiu_campus/main.dart' show PilotPage;
import 'package:accessible_navigation/fiu_pilot/api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'fiu_estimated45_test.dart' show key, tap, points, reply, payload;

const missing = {
  'detail': 'No suitable route found',
  'reason': 'incomplete_access_data',
};
const title = 'Accessibility data is incomplete';

class Fixture {
  final calls = <http.Request>[];
  http.Response strict = reply(missing, 404);
  http.Response preview = reply(payload());
  late final client = MockClient((r) async {
    if (r.method == 'GET') {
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
    calls.add(r);
    return r.url.path == '/routes/calculate' ? strict : preview;
  });
  Widget page({String profile = 'wheelchair', int revision = 0}) => MaterialApp(
    home: PilotPage(
      transport: client,
      showTiles: false,
      sharedMobility: profile,
      reportRevision: revision,
    ),
  );
  Future<void> select(
    WidgetTester t, {
    Size size = const Size(390, 844),
  }) async {
    await t.binding.setSurfaceSize(size);
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(page());
    await t.pumpAndSettle();
    await tap(t, key('from'));
    await tap(t, find.text('Car park · northwest corner'));
    await tap(t, key('to'));
    await tap(t, find.text('Car park · south bend middle'));
    await tap(t, key('calculate'));
  }
}

void main() {
  for (final size in [const Size(360, 640), const Size(1280, 800)]) {
    testWidgets('Strict first, explicit opt-in and no GPS at ${size.width}', (
      t,
    ) async {
      final f = Fixture();
      await f.select(t, size: size);
      expect(find.text(title), findsOneWidget);
      expect(f.calls.single.url.path, '/routes/calculate');
      final body = jsonDecode(f.calls.single.body);
      expect(body, {
        'start_node_id': 110,
        'end_node_id': 119,
        'profile': 'wheelchair',
      });
      expect(find.textContaining('No GPS guidance'), findsOneWidget);
      await tap(t, find.text('Show estimated routes'));
      expect(f.calls.length, 2);
      expect(f.calls.last.url.path, '/routes/estimated');
      expect(jsonDecode(f.calls.last.body), {
        ...body as Map,
        'acknowledge_unverified': true,
      });
      expect(find.text('Estimated route'), findsOneWidget);
      expect(find.text('66.19 m'), findsOneWidget);
      expect(key('routeWatch'), findsNothing);
      expect(key('campusNext'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('Cancel and back keep the points and never post consent', (
    t,
  ) async {
    final f = Fixture();
    await f.select(t);
    await tap(t, find.text('Cancel'));
    expect(f.calls.length, 1);
    expect(find.text('Car park · northwest corner'), findsOneWidget);
    expect(find.text('Car park · south bend middle'), findsOneWidget);
    await tap(t, key('calculate'));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text(title), findsNothing);
    expect(f.calls.map((r) => r.url.path), [
      '/routes/calculate',
      '/routes/calculate',
    ]);
  });
  testWidgets('Closure after opt-in never loops or restores a path', (t) async {
    final f = Fixture()..preview = reply({'detail': 'No estimated route'}, 404);
    await f.select(t);
    await tap(t, key('confirmEstimate'));
    expect(f.calls.length, 2);
    expect(find.textContaining('No estimated path'), findsOneWidget);
    expect(find.text(title), findsNothing);
    expect(key('routeWatch'), findsNothing);
    expect(find.text('Estimated route'), findsNothing);
  });
  testWidgets('Consent is invalid after profile changes', (t) async {
    final f = Fixture();
    await f.select(t);
    await t.pumpWidget(f.page(profile: 'standard'));
    await t.pumpAndSettle();
    await tap(t, key('confirmEstimate'));
    expect(f.calls.length, 1);
    expect(find.text('Estimated route'), findsNothing);
  });
  testWidgets('No offer for a generic 404 or server failure', (t) async {
    final f = Fixture()
      ..strict = reply({'detail': 'No suitable route found'}, 404);
    await f.select(t);
    expect(find.text(title), findsNothing);
    f.strict = reply(missing, 500);
    await tap(t, key('calculate'));
    expect(find.text(title), findsNothing);
    expect(f.calls.length, 2);
  });
  test('Only a precise manual calculation failure is eligible', () async {
    final api = PilotApi(MockClient((r) async => reply(missing, 404)));
    await expectLater(
      api.calculate(points, 110, 119, 'wheelchair'),
      throwsA(isA<IncompleteAccessData>()),
    );
    await expectLater(
      api.alternatives(points, 110, 119, 'wheelchair'),
      throwsA(isNot(isA<IncompleteAccessData>())),
    );
    await expectLater(
      api.estimates(points, 110, 119, 'wheelchair'),
      throwsA(isNot(isA<IncompleteAccessData>())),
    );
  });
}
