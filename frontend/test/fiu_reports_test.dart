import 'dart:convert';
import 'package:accessible_navigation/fiu_pilot/api.dart';
import 'package:accessible_navigation/fiu_reports/report_api.dart';
import 'package:accessible_navigation/fiu_reports/reports.dart';
import 'package:accessible_navigation/fiu_campus/places.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const notes = 'Demo only. A maintenance barrier blocks the path.';
const receipt = {
  'id': 17,
  'edge_id': 567,
  'report_type': 'road_damage',
  'description': notes,
  'status': 'pending',
};
const nodes = [
  {
    'id': 101,
    'name': 'Gate',
    'latitude': 35.2,
    'longitude': 33.1,
    'area_id': 42,
    'is_active': true,
  },
  {
    'id': 303,
    'name': 'Library',
    'latitude': 35.2,
    'longitude': 33.2,
    'area_id': 42,
    'is_active': true,
  },
];
const segments = [
  {'id': 567, 'start_node_id': 303, 'end_node_id': 101, 'is_active': true},
  {'id': 42, 'start_node_id': 101, 'end_node_id': 303, 'is_active': false},
  {'id': 20, 'start_node_id': 101, 'end_node_id': 404, 'is_active': true},
  {'id': 21, 'start_node_id': 303, 'end_node_id': 404, 'is_active': true},
];
http.Response reply(Object data, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(data)), status);
ReportApi makeApi(
  Future<http.Response> Function(http.Request) handler, [
  String token = 'test-token',
]) => ReportApi(PilotApi(MockClient(handler), area: 42), token);

void main() {
  test('English names keep the original search aliases', () {
    expect(searchable(localName('Pastry Shop')), 'pastane');
    expect(searchable(localName('Library')), 'kutuphane');
    expect(
      searchable(localName('West road · south end')),
      contains('bati yolu'),
    );
  });

  test('A guest cannot send a report', () async {
    var count = 0;
    final api = makeApi((r) async {
      count++;
      return reply({});
    }, '');
    await expectLater(
      api.submit(const Segment(567, 101, 303), 'road_damage', notes),
      throwsA(isA<ReportError>()),
    );
    expect(count, 0);
  });

  test(
    'Only connected outdoor segments survive, including reversed endpoints',
    () async {
      final api = makeApi((r) async {
        if (r.url.path == '/nodes') {
          return reply(nodes);
        }
        expect(r.url.path, '/edges');
        expect(r.url.queryParameters['node_id'], '101');
        return reply(segments);
      });
      final result = await api.segments(101, await api.pilot.load());
      expect(result.single.id, 567);
      expect(result.single.other, 303);
    },
  );

  test(
    'Report sends the actual area and edge without moderation or ownership fields',
    () async {
      final api = makeApi((r) async {
        expect(r.method, 'POST');
        expect(r.url.path, '/reports');
        expect(r.headers['authorization'], 'Bearer test-token');
        expect(jsonDecode(utf8.decode(r.bodyBytes)), {
          'edge_id': 567,
          'area_id': 42,
          'report_type': 'road_damage',
          'description': notes,
        });
        return reply(receipt, 201);
      });
      final report = await api.submit(
        const Segment(567, 101, 303),
        'road_damage',
        ' $notes ',
      );
      expect(report.state, 'Pending review');
      expect(report.id, 17);
    },
  );

  test('No request for a short description or invalid type', () async {
    var count = 0;
    final api = makeApi((r) async {
      count++;
      return reply({});
    });
    for (final (kind, text) in [('road_damage', 'short'), ('invalid', notes)]) {
      await expectLater(
        api.submit(const Segment(567, 101, 303), kind, text),
        throwsA(isA<ReportError>()),
      );
    }
    expect(count, 0);
  });

  test('Unexpected receipt or wrong edge never produces success', () async {
    for (final data in [
      {...receipt, 'edge_id': 25},
      {...receipt, 'status': 'approved'},
    ]) {
      final api = makeApi((r) async => reply(data, 201));
      await expectLater(
        api.submit(const Segment(567, 101, 303), 'road_construction', notes),
        throwsA(isA<ReportError>()),
      );
    }
  });

  test('My reports uses only the authenticated personal endpoint', () async {
    final api = makeApi((r) async {
      expect(r.url.path, '/reports/me');
      expect(r.headers['authorization'], 'Bearer test-token');
      return reply([
        receipt,
        {...receipt, 'id': 20, 'status': 'resolved'},
      ]);
    });
    final history = await api.mine();
    expect(history.first.state, 'Resolved');
    expect(history.last.state, 'Pending review');
  });

  for (final code in [401, 403, 422, 429, 503]) {
    test('HTTP $code is handled without exposing the response', () async {
      final api = makeApi((r) async => reply({'detail': 'private-data'}, code));
      await expectLater(
        api.mine(),
        throwsA(
          isA<ReportError>()
              .having((e) => e.expired, 'expired', code == 401)
              .having(
                (e) => e.message,
                'message',
                isNot(contains('private-data')),
              ),
        ),
      );
    });
  }

  testWidgets('Guests are prompted to sign in', (t) async {
    var guest = true;
    await t.pumpWidget(
      MaterialApp(
        home: ReportsPage(
          api: null,
          onLogin: () => guest = false,
          onExpired: () {},
        ),
      ),
    );
    expect(find.byKey(const ValueKey('sendReport')), findsNothing);
    await t.tap(find.text('Sign in to report'));
    expect(guest, isFalse);
  });

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('Choose a segment, send once and view status • ${size.width}', (
      t,
    ) async {
      await t.binding.setSurfaceSize(size);
      addTearDown(() => t.binding.setSurfaceSize(null));
      var sent = 0;
      final api = makeApi((r) async {
        if (r.url.path == '/nodes') {
          return reply(nodes);
        }
        if (r.url.path == '/edges') {
          return reply(segments);
        }
        if (r.url.path == '/reports/me') {
          return reply([receipt]);
        }
        sent++;
        return reply(receipt, 201);
      });
      await t.pumpWidget(
        MaterialApp(
          home: ReportsPage(
            api: api,
            initialPoint: 101,
            onLogin: () {},
            onExpired: () {},
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.byKey(const ValueKey('Connecting segment')));
      await tap(find.textContaining('· #567').last);
      await tap(find.byKey(const ValueKey('Obstacle type')));
      await tap(find.text('Road damage').last);
      await t.enterText(find.byKey(const ValueKey('reportNotes')), notes);
      await t.pumpAndSettle();
      final button = t.widget<FilledButton>(
        find.byKey(const ValueKey('sendReport')),
      );
      final send = button.onPressed!;
      send();
      send();
      await t.pumpAndSettle();
      expect(sent, 1);
      expect(find.textContaining('Report #17 submitted'), findsOneWidget);
      await tap(find.text('My reports'));
      expect(find.text('Pending review · Segment #567'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
