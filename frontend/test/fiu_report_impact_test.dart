import 'dart:convert';

import 'package:accessible_navigation/fiu_account/dashboard.dart';
import 'package:accessible_navigation/fiu_account/dashboard_api.dart';
import 'package:accessible_navigation/fiu_pilot/api.dart' show PilotApi;
import 'package:accessible_navigation/fiu_reports/moderation_api.dart';
import 'package:accessible_navigation/fiu_reports/moderation.dart';
import 'package:accessible_navigation/fiu_reports/public_api.dart';
import 'package:accessible_navigation/fiu_reports/report_api.dart';
import 'package:accessible_navigation/fiu_reports/report_demo.dart';
import 'package:accessible_navigation/fiu_reports/report_impact.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

const sample = {
  'id': 16,
  'area_id': 1,
  'edge_id': 18,
  'report_type': 'temporary_obstacle',
  'status': 'pending',
  'description': 'Example path barrier.',
};
const stats = {
  'area_id': 1,
  'area_name': 'Test',
  'generated_at': '2026-12-26T20:00:00Z',
  'accounts': 2,
  'enabled': 2,
  'admins': 1,
  'new_accounts': 1,
  'reports': 0,
  'new_reports': 0,
  'pending': 0,
  'approved': 0,
  'expired_approved': 0,
  'rejected': 0,
  'resolved': 0,
};
http.Response reply(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
PilotApi pilot(Object Function(http.Request) response) => PilotApi(
  MockClient((r) async => reply(response(r))),
  area: 1,
  base: 'https://campus.example',
);
Finder key(String s) => find.byKey(ValueKey(s));
Future<void> tap(WidgetTester t, Finder f) async {
  expect(f, findsOneWidget);
  await Scrollable.ensureVisible(t.element(f), alignment: .5);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  test('Temporary obstacles submit against a real selected segment', () async {
    final api = ReportApi(
      pilot((r) {
        expect(r.url.path, '/reports');
        expect(r.method, 'POST');
        expect(jsonDecode(r.body)['report_type'], 'temporary_obstacle');
        return sample;
      }),
      'demo-token',
    );
    final result = await api.submit(
      const Segment(18, 1, 2),
      'temporary_obstacle',
      'Example path barrier.',
    );
    expect(result.label, 'Temporary obstacle');
  });
  test('Impact serialization and validation follow API limits', () {
    final rule = ReportImpact(ImpactMode.penalty, [
      'crutches',
      'wheelchair',
    ], multiplier: 2);
    expect(rule.toJson(), {
      'impact_type': 'cost_penalty',
      'affected_profiles': ['wheelchair', 'crutches'],
      'cost_multiplier': 2.0,
    });
    expect(rule.matches(ReportImpact.read(rule.toJson())), isTrue);
    expect(rule.allowed('road_construction'), isFalse);
    expect(rule.allowed('road_damage'), isTrue);
    for (final m in [1.0, 11.0, double.nan, double.infinity]) {
      expect(
        ReportImpact(ImpactMode.penalty, ['wheelchair'], multiplier: m).valid,
        isFalse,
      );
    }
    expect(
      ReportImpact.read({
        'impact_type': 'profile_block',
        'affected_profiles': ['wheelchair', 'wheelchair'],
      }),
      isNull,
    );
    expect(
      ReportImpact.read({
        'impact_type': 'profile_block',
        'affected_profiles': ['unknown'],
      }),
      isNull,
    );
    expect(
      ReportImpact.read({'impact_type': 'full_block', 'cost_multiplier': 2}),
      isNull,
    );
  });
  test(
    'Impossible review actions and marked demos never send an approval',
    () async {
      var writes = 0;
      final api = ModerationApi(
        pilot((r) {
          writes++;
          return {};
        }),
        'demo-token',
      );
      final selection = ReportImpact(ImpactMode.selected, ['wheelchair']);
      for (final (row, decision, rule) in [
        (sample, 'rejected', selection),
        (sample, 'approved', ReportImpact(ImpactMode.selected, [])),
        (
          {...sample, 'report_type': 'road_construction'},
          'approved',
          selection,
        ),
        (
          {...sample, 'description': 'DEMO TEST - Temporary obstacle'},
          'approved',
          const ReportImpact.full(),
        ),
      ]) {
        await expectLater(
          api.review(ReviewItem.read(row), decision, 'Demo note', impact: rule),
          throwsA(isA<ReportError>()),
        );
      }
      expect(writes, 0);
    },
  );
  test('A changed segment or impact cannot be shown as success', () async {
    final rule = ReportImpact(ImpactMode.selected, ['wheelchair']);
    for (final changes in [
      {'edge_id': 19},
      {
        'routing_impact': {'impact_type': 'full_block'},
      },
    ]) {
      final api = ModerationApi(
        pilot(
          (r) => {
            ...sample,
            'status': 'approved',
            'routing_impact': rule.toJson(),
            ...changes,
          },
        ),
        'demo-token',
      );
      await expectLater(
        api.review(
          ReviewItem.read(sample),
          'approved',
          'Demo note',
          impact: rule,
        ),
        throwsA(isA<ReportError>()),
      );
    }
  });
  test('Public descriptions only use known profile labels', () async {
    final api = PublicReportsApi(
      pilot(
        (r) => [
          {
            ...sample,
            'edge_id': null,
            'status': 'approved',
            'routing_impact': {
              'impact_type': 'profile_block',
              'affected_profiles': ['wheelchair'],
            },
          },
          {
            ...sample,
            'id': 17,
            'edge_id': null,
            'status': 'approved',
            'routing_impact': {
              'impact_type': 'profile_block',
              'affected_profiles': ['private'],
            },
          },
        ],
      ),
    );
    final rows = await api.load({});
    expect(
      rows.singleWhere((r) => r.id == 16).impact,
      'Blocked for Wheelchair',
    );
    expect(
      rows.singleWhere((r) => r.id == 17).impact,
      isNot(contains('private')),
    );
  });
  test(
    'Fictional route changes only for affected profiles and sufficient cost',
    () {
      expect(samplePath(const ReportImpact.full(), 'standard').direct, isNull);
      expect(
        samplePath(
          ReportImpact(ImpactMode.selected, ['wheelchair']),
          'standard',
        ).detour,
        isFalse,
      );
      expect(
        samplePath(
          ReportImpact(ImpactMode.penalty, ['wheelchair'], multiplier: 1.5),
          'wheelchair',
        ).direct,
        60,
      );
      expect(
        samplePath(
          ReportImpact(ImpactMode.penalty, ['wheelchair'], multiplier: 2),
          'wheelchair',
        ).detour,
        isTrue,
      );
    },
  );
  testWidgets('Admin review requires a note and selection before one PATCH', (
    t,
  ) async {
    var body = <String, dynamic>{};
    var writes = 0;
    final api = ModerationApi(
      pilot((r) {
        if (r.method == 'PATCH') {
          body = jsonDecode(r.body);
          writes++;
          return {...sample, ...body};
        }
        return [
          {...sample, ...body},
        ];
      }),
      'demo-token',
    );
    await t.pumpWidget(
      MaterialApp(
        home: ModerationPage(
          api: api,
          onBack: () {},
          onExpired: () {},
          onChanged: () {},
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, key('review-16-approved'));
    await tap(t, key('impact-cost_penalty'));
    await t.enterText(find.byType(TextField), 'Checked segment and report.');
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(key('confirmReview')).onPressed, isNull);
    await tap(t, key('affected-crutches'));
    await tap(t, find.text('×3.0'));
    expect(writes, 0);
    await tap(t, key('confirmReview'));
    expect(writes, 1);
    expect(body, {
      'edge_id': 18,
      'status': 'approved',
      'review_note': 'Checked segment and report.',
      'routing_impact': {
        'impact_type': 'cost_penalty',
        'affected_profiles': ['crutches'],
        'cost_multiplier': 3.0,
      },
    });
    expect(find.text('Route cost ×3.0 for Crutches'), findsOneWidget);
  });
  for (final width in [360.0, 1050.0]) {
    testWidgets(
      'Demo review, comparison and resolution stay isolated at $width',
      (t) async {
        await t.binding.setSurfaceSize(Size(width, 740));
        addTearDown(() => t.binding.setSurfaceSize(null));
        var requests = 0;
        final api = DashboardApi(
          pilot((r) {
            requests++;
            return stats;
          }),
          'mock-only',
        );
        await t.pumpWidget(MaterialApp(home: DashboardPage(api: api)));
        await t.pumpAndSettle();
        await tap(t, key('openReportDemo'));
        await tap(t, find.text('Submit sample report'));
        expect(find.text('1 awaiting review · 0% reviewed'), findsOneWidget);
        await tap(t, find.text('Approve'));
        await tap(t, key('impact-profile_block'));
        expect(t.widget<FilledButton>(key('confirmReview')).onPressed, isNull);
        await tap(t, key('affected-wheelchair'));
        await tap(t, key('confirmReview'));
        expect(find.text('Wheelchair · Detour'), findsOneWidget);
        await tap(t, key('demo-standard'));
        expect(find.text('Standard · Direct path'), findsOneWidget);
        await tap(t, key('demo-wheelchair'));
        await tap(t, find.text('Resolve'));
        await tap(t, key('confirmReview'));
        expect(find.text('Wheelchair · Direct path'), findsOneWidget);
        await tap(t, find.text('End demo'));
        expect(find.text('0 awaiting review'), findsOneWidget);
        expect(requests, 1);
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets('Cancel, reject, reset and close a sample without a server', (
    t,
  ) async {
    await t.pumpWidget(const MaterialApp(home: ReportDemo()));
    await tap(t, find.text('Submit sample report'));
    await tap(t, find.text('Reject'));
    await tap(t, find.text('Cancel'));
    expect(find.text('Pending review'), findsOneWidget);
    await tap(t, find.text('Reject'));
    await tap(t, key('confirmReview'));
    expect(find.text('Rejected'), findsOneWidget);
    await tap(t, find.text('Start over'));
    expect(find.text('No sample reports yet'), findsOneWidget);
  });

  testWidgets(
    'Large text and a narrow display support the entire demo decision',
    (t) async {
      await t.binding.setSurfaceSize(const Size(320, 680));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.7)),
            child: child!,
          ),
          home: const ReportDemo(),
        ),
      );
      await tap(t, find.text('Submit sample report'));
      await tap(t, find.text('Approve'));
      await tap(t, key('impact-cost_penalty'));
      await tap(t, key('affected-limited_mobility'));
      await tap(t, key('confirmReview'));
      await tap(t, key('demo-limited_mobility'));
      expect(find.text('Limited mobility · Detour'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
