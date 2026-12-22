import 'dart:async';
import 'dart:convert';

import 'package:accessible_navigation/fiu_campus/main.dart' as campus;
import 'package:accessible_navigation/fiu_pilot/api.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

const points = {
  81: StopPoint(81, 'West', LatLng(35.3294139, 33.3610304)),
  95: StopPoint(95, 'East', LatLng(35.3294677, 33.3619863)),
};

http.Response nodes() => http.Response(
  jsonEncode([
    for (final p in points.values)
      {
        'id': p.id,
        'name': p.name,
        'area_id': 36,
        'is_active': true,
        'floor_id': null,
        'latitude': p.position.latitude,
        'longitude': p.position.longitude,
      },
  ]),
  200,
);

void checkGet(http.Request request) {
  expectSync(request.method, 'GET');
  expectSync(request.url.path, '/nodes');
  expectSync(request.url.queryParameters['area_id'], '36');
}

void main() {
  testWidgets('A slow campus response survives the normal route timeout', (
    t,
  ) async {
    final first = Completer<http.Response>();
    var calls = 0;
    final client = MockClient((r) {
      checkGet(r);
      calls++;
      return first.future;
    });
    addTearDown(client.close);
    final pending = PilotApi(client, area: 36).load();
    await t.pump(const Duration(seconds: 20));
    expect(calls, 1);
    first.complete(nodes());
    await t.pump();
    expect((await pending).keys, orderedEquals(points.keys));
  });

  testWidgets('Retry a temporarily unavailable campus server once', (t) async {
    for (final status in [502, 503, 504]) {
      var calls = 0;
      final client = MockClient((r) async {
        checkGet(r);
        return ++calls == 1 ? http.Response('Starting', status) : nodes();
      });
      final pending = PilotApi(client, area: 36).load();
      await t.pump();
      await t.pump(const Duration(seconds: 2));
      expect((await pending).length, 2);
      expect(calls, 2);
      client.close();
    }
  });

  testWidgets('Retry a transient campus connection error once', (t) async {
    var calls = 0;
    final client = MockClient((r) async {
      checkGet(r);
      if (++calls == 1) {
        throw http.ClientException('Temporary connection error');
      }
      return nodes();
    });
    addTearDown(client.close);
    final pending = PilotApi(client, area: 36).load();
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    expect((await pending).length, 2);
    expect(calls, 2);
  });

  testWidgets('Retry a timed out campus request and ignore its late result', (
    t,
  ) async {
    final first = Completer<http.Response>();
    var calls = 0;
    final client = MockClient((r) async {
      checkGet(r);
      if (++calls == 1) return first.future;
      return nodes();
    });
    addTearDown(client.close);
    final pending = PilotApi(client, area: 36).load();
    await t.pump(const Duration(seconds: 60));
    await t.pump(const Duration(seconds: 2));
    final result = await pending;
    expect(result.length, 2);
    expect(calls, 2);
    first.complete(http.Response('[]', 200));
    await t.pump();
    expect(result.length, 2);
  });

  testWidgets('Stop after the second temporary failure', (t) async {
    var calls = 0;
    final client = MockClient((r) async {
      checkGet(r);
      calls++;
      return http.Response('Starting', 503);
    });
    addTearDown(client.close);
    final assertion = expectLater(
      PilotApi(client, area: 36).load(),
      throwsA(
        isA<PilotError>().having(
          (e) => e.message,
          'message',
          contains('unavailable'),
        ),
      ),
    );
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    await assertion;
    expect(calls, 2);
  });

  test('Do not retry rate limits, other HTTP errors or invalid JSON', () async {
    for (final status in [200, 400, 401, 404, 429]) {
      var calls = 0;
      final client = MockClient((r) async {
        checkGet(r);
        calls++;
        return http.Response('not JSON', status);
      });
      await expectLater(
        PilotApi(client, area: 36).load(),
        throwsA(isA<PilotError>()),
      );
      expect(calls, 1);
      client.close();
    }
  });

  testWidgets('Route POST timeout stays at twelve seconds without retry', (
    t,
  ) async {
    final gate = Completer<http.Response>();
    var calls = 0;
    final client = MockClient((r) {
      expectSync(r.method, 'POST');
      expectSync(r.url.path, '/routes/calculate');
      calls++;
      return gate.future;
    });
    addTearDown(client.close);
    final assertion = expectLater(
      PilotApi(client, area: 36).calculate(points, 81, 95, 'standard'),
      throwsA(
        isA<PilotError>().having(
          (e) => e.message,
          'message',
          'Request timed out. Try again.',
        ),
      ),
    );
    await t.pump(const Duration(seconds: 12));
    await assertion;
    expect(calls, 1);
    gate.complete(http.Response('{}', 200));
    await t.pump();
  });

  testWidgets('The page explains startup while the server is waking', (
    t,
  ) async {
    final gate = Completer<http.Response>();
    final client = MockClient((r) {
      checkGet(r);
      return gate.future;
    });
    addTearDown(client.close);
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(home: campus.PilotPage(transport: client, showTiles: false)),
    );
    await t.pump(const Duration(seconds: 20));
    expect(find.text('Connecting to the campus server…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    gate.complete(nodes());
    await t.pumpAndSettle();
    expect(find.text('Connecting to the campus server…'), findsNothing);
    expect(find.byKey(const ValueKey('calculate')), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
