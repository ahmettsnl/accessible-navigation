import 'dart:convert';

import 'package:accessible_navigation/fiu_account/auth_api.dart';
import 'package:accessible_navigation/fiu_account/navigation_profile.dart';
import 'package:accessible_navigation/fiu_account/main.dart' show AccountShell;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _user = Session(
  'demo',
  'user@example.com',
  'Test Person',
  'User',
  'wheelchair',
);
const _data = <String, dynamic>{
  'phone': '+90 555 000 0000',
  'address': 'Girne demo street',
  'disability_type': 'Prefer not to say',
  'emergency_name': 'Test Contact',
  'emergency_phone': '0123456789',
  'favorite_node_id': 8,
  'favorite_area_id': 1,
};
http.Response _json(Object? v) =>
    http.Response.bytes(utf8.encode(jsonEncode(v)), 200);
Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  test('Reject short, alphabetic and empty entries', () {
    expect(navigationFieldError('phone', '+90 (555) 000-0000'), isNull);
    expect(navigationFieldError('phone', '1x8005551111'), isNotNull);
    expect(navigationFieldError('emergency_phone', '123'), isNotNull);
    expect(navigationFieldError('address', '  '), isNotNull);
  });

  test('Account details only go to the owner endpoint', () async {
    final api = AuthApi(
      MockClient((r) async {
        expect(r.url.path, '/auth/me/navigation');
        expect(r.headers['authorization'], 'Bearer demo');
        expect(r.method, 'PATCH');
        expect(jsonDecode(utf8.decode(r.bodyBytes)), _data);
        return _json({'profile': _data});
      }),
    );
    addTearDown(api.client.close);
    expect(await NavigationStore(api, _user).request(_data), _data);
  });

  test('An expired session is reported to the shell', () async {
    final api = AuthApi(MockClient((_) async => http.Response('', 401)));
    addTearDown(api.client.close);
    await expectLater(
      NavigationStore(api, _user).request(),
      throwsA(isA<AuthFailure>().having((e) => e.expired, 'expired', true)),
    );
  });

  testWidgets(
    'A saved destination is offered only after loading the signed-in profile',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 740);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      final api = AuthApi(MockClient((r) async => _json({'profile': _data})));
      addTearDown(api.client.close);
      int? choice;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  choice = await Navigator.of(ctx).push<int>(
                    MaterialPageRoute<int>(
                      builder: (_) => NavigationProfilePage(
                        store: NavigationStore(api, _user),
                        area: 1,
                        places: () async => {8: 'West point'},
                        forRoute: true,
                        onExpired: () {},
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await _tap(t, find.text('Open'));
      expect(find.text('West point'), findsWidgets);
      await _tap(t, _key('use-navigation'));
      expect(choice, 8);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Guest planner opens without a profile request', (t) async {
    var authCalls = 0;
    final auth = MockClient((_) async {
      authCalls++;
      return http.Response('', 401);
    });
    const area = int.fromEnvironment('AREA_ID', defaultValue: 36);
    final map = MockClient(
      (r) async => _json(
        r.url.path == '/nodes'
            ? [
                {
                  'id': 81,
                  'area_id': area,
                  'is_active': true,
                  'latitude': 35.3294139,
                  'longitude': 33.3610304,
                },
                {
                  'id': 95,
                  'area_id': area,
                  'is_active': true,
                  'latitude': 35.3294677,
                  'longitude': 33.3619863,
                },
              ]
            : [],
      ),
    );
    addTearDown(map.close);
    await t.pumpWidget(
      MaterialApp(
        home: AccountShell(authClient: auth, mapClient: map, showTiles: false),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Plan your route'), findsOneWidget);
    await _tap(t, _key('personal-route'));
    await _tap(t, find.text('Continue as a guest'));
    expect(authCalls, 0);
    expect(find.text('Plan your route'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('Incomplete forms stay local and saved details can be removed', (
    t,
  ) async {
    Map<String, dynamic>? stored;
    var writes = 0;
    final api = AuthApi(
      MockClient((r) async {
        if (r.method == 'PATCH') {
          writes++;
          final payload =
              jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
          stored = payload['clear'] == true ? null : payload;
        }
        return _json({'profile': stored});
      }),
    );
    addTearDown(api.client.close);
    await t.pumpWidget(
      MaterialApp(
        home: NavigationProfilePage(
          store: NavigationStore(api, _user),
          area: 1,
          places: () async => {8: 'West point'},
          forRoute: false,
          onExpired: () {},
        ),
      ),
    );
    await t.pumpAndSettle();
    await _tap(t, _key('save-navigation'));
    expect(writes, 0);
    for (final entry in _data.entries) {
      if (entry.value is String) {
        final field = _key('nav-${entry.key}');
        await t.ensureVisible(field);
        await t.enterText(field, entry.value as String);
        await t.pumpAndSettle();
      }
    }
    await _tap(t, _key('save-navigation'));
    expect(stored?['phone'], _data['phone']);
    expect(stored?.containsKey('user_id'), isFalse);
    expect(stored?['favorite_node_id'], isNull);
    await _tap(t, find.text('Remove navigation details'));
    await _tap(t, find.text('Remove'));
    expect(writes, 2);
    expect(stored, isNull);
    expect(t.takeException(), isNull);
  });
}
