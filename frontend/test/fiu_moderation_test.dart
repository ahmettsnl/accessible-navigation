import 'dart:convert';
import 'package:accessible_navigation/fiu_pilot/api.dart';
import 'package:accessible_navigation/fiu_reports/moderation_api.dart';
import 'package:accessible_navigation/fiu_reports/moderation.dart';
import 'package:accessible_navigation/fiu_reports/public_api.dart';
import 'package:accessible_navigation/fiu_reports/report_api.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

const pending = {
  'id': 17,
  'area_id': 42,
  'edge_id': 567,
  'status': 'pending',
  'report_type': 'road_construction',
  'description': 'Synthetic obstacle for tests only.',
};
const points = {
  101: StopPoint(101, 'Gate', LatLng(35.2, 33.1)),
  303: StopPoint(303, 'Library', LatLng(35.2, 33.2)),
};
http.Response reply(Object data, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(data)), status);
PilotApi pilot(Future<http.Response> Function(http.Request) handler) =>
    PilotApi(MockClient(handler), area: 42);

void main() {
  test(
    'Admin queue is authenticated and limited to the intended area',
    () async {
      final api = ModerationApi(
        pilot((r) async {
          expect(r.url.path, '/admin/reports');
          expect(r.url.queryParameters['area_id'], '42');
          expect(r.headers['authorization'], 'Bearer admin-test');
          return reply([
            {...pending, 'area_id': 99},
            {...pending, 'id': 20, 'status': 'approved'},
            pending,
          ]);
        }),
        'admin-test',
      );
      final items = await api.list();
      expect(items.map((r) => r.report.id), [17, 20]);
      expect(items.first.actions, ['approved', 'rejected']);
      expect(items.last.actions, ['resolved']);
    },
  );

  test('Approval uses the real segment and a review note', () async {
    final api = ModerationApi(
      pilot((r) async {
        expect(r.method, 'PATCH');
        expect(r.url.path, '/admin/reports/17');
        expect(r.headers['authorization'], 'Bearer admin-test');
        expect(jsonDecode(utf8.decode(r.bodyBytes)), {
          'status': 'approved',
          'edge_id': 567,
          'review_note': 'Verified in isolated test.',
        });
        return reply({...pending, 'status': 'approved'});
      }),
      'admin-test',
    );
    final result = await api.review(
      ReviewItem.read(pending),
      'approved',
      ' Verified in isolated test. ',
    );
    expect(result.report.status, 'approved');
  });

  test('Resolve and reject send no replacement segment', () async {
    for (final (old, next) in [
      ('approved', 'resolved'),
      ('pending', 'rejected'),
    ]) {
      final api = ModerationApi(
        pilot((r) async {
          expect(jsonDecode(utf8.decode(r.bodyBytes)), {
            'status': next,
            'review_note': 'Test cleanup.',
          });
          return reply({...pending, 'status': next});
        }),
        'admin-test',
      );
      await api.review(
        ReviewItem.read({...pending, 'status': old}),
        next,
        'Test cleanup.',
      );
    }
  });

  test(
    'Invalid actions, missing segment and other area are not submitted',
    () async {
      var count = 0;
      final api = ModerationApi(
        pilot((r) async {
          count++;
          return reply({});
        }),
        'admin-test',
      );
      for (final row in [
        {...pending, 'status': 'resolved'},
        {...pending, 'edge_id': null},
        {...pending, 'area_id': 99},
      ]) {
        await expectLater(
          api.review(ReviewItem.read(row), 'approved', 'Verified in test.'),
          throwsA(isA<ReportError>()),
        );
      }
      await expectLater(
        api.review(ReviewItem.read(pending), 'approved', 'x'),
        throwsA(isA<ReportError>()),
      );
      expect(count, 0);
    },
  );

  for (final code in [401, 403]) {
    test('Admin request handles HTTP $code', () async {
      final api = ModerationApi(
        pilot((r) async => reply({'detail': 'private'}, code)),
        'admin-test',
      );
      await expectLater(
        api.list(),
        throwsA(
          isA<ReportError>()
              .having((e) => e.expired, 'expired', code == 401)
              .having((e) => e.message, 'message', isNot(contains('private'))),
        ),
      );
    });
  }

  test('Wrong review receipt must not confirm success', () async {
    final api = ModerationApi(
      pilot((r) async => reply({...pending, 'id': 99, 'status': 'approved'})),
      'admin-test',
    );
    await expectLater(
      api.review(ReviewItem.read(pending), 'approved', 'Verified in test.'),
      throwsA(isA<ReportError>()),
    );
  });

  test(
    'Public endpoint is unauthenticated and segment midpoint uses real nodes',
    () async {
      final calls = <String>[];
      final api = PublicReportsApi(
        pilot((r) async {
          calls.add(r.url.path);
          expect(r.headers['authorization'], isNull);
          if (r.url.path == '/reports/public') {
            expect(r.url.queryParameters['area_id'], '42');
            return reply([
              {
                ...pending,
                'status': 'approved',
                'routing_impact': {'impact_type': 'full_block'},
              },
              {...pending, 'id': 18},
              {...pending, 'id': 19, 'status': 'resolved'},
              {...pending, 'id': 20, 'area_id': 999, 'status': 'approved'},
            ]);
          }
          expect(r.url.path, '/edges/567');
          return reply({
            'id': 567,
            'start_node_id': 101,
            'end_node_id': 303,
            'is_active': true,
          });
        }),
      );
      final result = await api.load(points);
      expect(result.single.id, 17);
      expect(result.single.position!.latitude, closeTo(35.2, 0.000001));
      expect(result.single.position!.longitude, closeTo(33.15, 0.000001));
      expect(result.single.impact, 'Blocked connection');
      expect(calls, ['/reports/public', '/edges/567']);
    },
  );

  test(
    'Public response without status is supported and unmapped reports stay in the list',
    () async {
      final api = PublicReportsApi(
        pilot(
          (r) async => r.url.path == '/reports/public'
              ? reply([
                  {'id': 18, 'edge_id': 567, 'report_type': 'road_damage'},
                ])
              : reply({
                  'id': 567,
                  'start_node_id': 101,
                  'end_node_id': 999,
                  'is_active': true,
                }),
        ),
      );
      final result = await api.load(points);
      expect(result.single.id, 18);
      expect(result.single.position, isNull);
    },
  );

  test('Resolved or absent reports produce no public markers', () async {
    final api = PublicReportsApi(pilot((r) async => reply([])));
    expect(await api.load(points), isEmpty);
  });

  test(
    'A failed public refresh cannot be interpreted as no obstacles',
    () async {
      final api = PublicReportsApi(pilot((r) async => reply({}, 503)));
      await expectLater(api.load(points), throwsA(isA<ReportError>()));
    },
  );

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('Admin confirmation, approval and resolution • ${size.width}', (
      t,
    ) async {
      await t.binding.setSurfaceSize(size);
      addTearDown(() => t.binding.setSurfaceSize(null));
      var status = 'pending', writes = 0, changes = 0;
      final api = ModerationApi(
        pilot((r) async {
          if (r.method == 'PATCH') {
            writes++;
            status = jsonDecode(utf8.decode(r.bodyBytes))['status'] as String;
            return reply({...pending, 'status': status});
          }
          return reply([
            {...pending, 'status': status},
          ]);
        }),
        'admin-test',
      );
      await t.pumpWidget(
        MaterialApp(
          home: ModerationPage(
            api: api,
            onBack: () {},
            onExpired: () {},
            onChanged: () => changes++,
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

      await tap(find.byKey(const ValueKey('review-17-approved')));
      expect(writes, 0);
      await tap(find.text('Cancel'));
      expect(writes, 0);
      await tap(find.byKey(const ValueKey('review-17-approved')));
      await t.enterText(find.byType(TextField), 'Synthetic test approval.');
      await t.pumpAndSettle();
      await tap(find.widgetWithText(FilledButton, 'Approve').last);
      expect(writes, 1);
      expect(changes, 1);
      expect(find.byKey(const ValueKey('review-17-resolved')), findsOneWidget);
      await tap(find.byKey(const ValueKey('review-17-resolved')));
      await t.enterText(find.byType(TextField), 'Synthetic test cleanup.');
      await t.pumpAndSettle();
      await tap(find.widgetWithText(FilledButton, 'Resolve').last);
      expect(writes, 2);
      expect(changes, 2);
      expect(find.byKey(const ValueKey('review-17-resolved')), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
