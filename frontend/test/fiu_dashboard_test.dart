import 'dart:convert';

import 'package:accessible_navigation/fiu_account/account.dart';
import 'package:accessible_navigation/fiu_account/auth_api.dart';
import 'package:accessible_navigation/fiu_account/dashboard.dart';
import 'package:accessible_navigation/fiu_account/dashboard_api.dart';
import 'package:accessible_navigation/fiu_pilot/api.dart' show PilotApi;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _data = {
  'area_id': 1,
  'area_name': 'FIU',
  'generated_at': '2026-12-26T20:00:00Z',
  'accounts': 12,
  'enabled': 10,
  'admins': 1,
  'new_accounts': 3,
  'reports': 4,
  'new_reports': 2,
  'pending': 1,
  'approved': 2,
  'expired_approved': 1,
  'rejected': 0,
  'resolved': 1,
};
http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);
DashboardApi _api(http.Response Function(http.Request) handle) => DashboardApi(
  PilotApi(
    MockClient((r) async => handle(r)),
    area: 1,
    base: 'https://example.test/',
  ),
  'mock-only',
);
Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Widget _page(DashboardApi api) => MaterialApp(home: DashboardPage(api: api));
void main() {
  test('Dashboard sends an authenticated area-specific GET', () async {
    final api = _api((r) {
      expect(r.method, 'GET');
      expect(
        r.url.toString(),
        'https://example.test/admin/dashboard?area_id=1',
      );
      expect(r.headers['Authorization'], 'Bearer mock-only');
      return _json(_data);
    });
    expect((await api.summary()).counts['pending'], 1);
  });
  test('Malformed or cross-campus summaries never become zeros', () async {
    for (final body in [
      {..._data, 'area_id': 9},
      {..._data, 'pending': -1},
      {..._data, 'reports': 100},
      {..._data, 'enabled': 13},
      {..._data}..remove('admins'),
    ]) {
      await expectLater(
        _api((_) => _json(body)).summary(),
        throwsA(isA<DashboardFailure>()),
      );
    }
  });
  test('Both admin resources reject expired or revoked access', () async {
    for (final status in [401, 403]) {
      final api = _api((_) => _json({}, status));
      final denied = throwsA(
        isA<DashboardFailure>().having((e) => e.expired, 'expired', true),
      );
      await expectLater(api.summary(), denied);
      await expectLater(api.directory('all'), denied);
    }
  });
  test('Directory rejects repeated cursors and filter mismatches', () async {
    final api = _api(
      (_) => _json({
        'items': [
          {'id': 5, 'full_name': 'A', 'role': 'admin', 'is_active': true},
        ],
        'next_before': 5,
      }),
    );
    await expectLater(
      api.directory('all', before: 5),
      throwsA(isA<DashboardFailure>()),
    );
    await expectLater(
      api.directory('disabled'),
      throwsA(isA<DashboardFailure>()),
    );
  });
  testWidgets('Account shortcut is restricted to administrators', (t) async {
    var clicks = 0;
    final api = AuthApi(MockClient((_) async => _json({}, 500)));
    for (final role in [null, 'User', 'Administrator']) {
      await t.pumpWidget(
        MaterialApp(
          home: AccountPage(
            key: ValueKey(role),
            api: api,
            session: role == null
                ? null
                : Session(
                    'mock',
                    'demo@example.org',
                    'Demo User',
                    role,
                    'standard',
                  ),
            onMap: () {},
            onSession: (_) {},
            onDashboard: () {
              clicks++;
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      final shortcut = find.byKey(const ValueKey('adminDashboard'));
      if (role == 'Administrator') {
        await _tap(t, shortcut);
      } else {
        expect(shortcut, findsNothing);
      }
    }
    expect(clicks, 1);
  });
  testWidgets('No report data shows an empty state after retry and refresh', (
    t,
  ) async {
    var n = 0;
    final api = _api((_) {
      n++;
      if (n == 1) {
        return _json({}, 503);
      }
      if (n == 2) {
        return _json({
          ..._data,
          'reports': 0,
          'pending': 0,
          'approved': 0,
          'expired_approved': 0,
          'new_reports': 0,
          'resolved': 0,
        });
      }
      return _json(_data);
    });
    await t.pumpWidget(_page(api));
    await t.pumpAndSettle();
    expect(find.text('0 awaiting review'), findsNothing);
    await _tap(t, find.text('Retry'));
    expect(find.text('No reports in this area yet.'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    await t.tap(find.byTooltip('Refresh dashboard'));
    await t.pumpAndSettle();
    expect(find.text('1 awaiting review'), findsOneWidget);
    expect(find.textContaining('75.0%'), findsOneWidget);
  });
  testWidgets(
    'Small screen loads directory on demand and resets the cursor on filtering',
    (t) async {
      await t.binding.setSurfaceSize(const Size(360, 740));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final calls = <Map<String, String>>[];
      final api = _api((r) {
        if (r.url.path == '/admin/dashboard') {
          return _json(_data);
        }
        expect(r.url.path, '/admin/dashboard/accounts');
        final q = r.url.queryParameters;
        calls.add(q);
        final first = q['before'] == null && q['state'] == 'all';
        return _json({
          'items': [
            {
              'id': first ? 9 : 4,
              'full_name': first ? 'Şule' : 'Bora',
              'role': 'user',
              'is_active': first,
            },
          ],
          'next_before': first ? 9 : null,
        });
      });
      await t.pumpWidget(_page(api));
      await t.pumpAndSettle();
      expect(calls, isEmpty);
      await _tap(t, find.byKey(const ValueKey('browseAccounts')));
      expect(find.text('Şule'), findsOneWidget);
      await _tap(t, find.text('Next'));
      expect(calls.last['before'], '9');
      expect(find.text('Page 2'), findsOneWidget);
      await _tap(t, find.byKey(const ValueKey('filter-disabled')));
      expect(calls.last, {'state': 'disabled', 'limit': '10'});
      expect(find.text('Bora'), findsOneWidget);
      expect(find.text('Page 2'), findsNothing);
      await _tap(t, find.text('Hide accounts'));
      expect(find.text('Bora'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  for (final denied in [false, true]) {
    testWidgets(
      denied
          ? 'Revoked session exits the dashboard'
          : 'Review shortcut returns the moderation action',
      (t) async {
        DashboardAction? result;
        final api = _api((_) => _json(_data, denied ? 403 : 200));
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    result = await Navigator.of(context).push<DashboardAction>(
                      MaterialPageRoute(
                        builder: (_) => DashboardPage(api: api),
                      ),
                    );
                  },
                  child: const Text('Open panel'),
                ),
              ),
            ),
          ),
        );
        await _tap(t, find.text('Open panel'));
        if (!denied) {
          await _tap(t, find.byKey(const ValueKey('openReviewQueue')));
        }
        expect(
          result,
          denied ? DashboardAction.expired : DashboardAction.review,
        );
      },
    );
  }
}
