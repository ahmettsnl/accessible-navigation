import 'dart:convert';
import 'package:accessible_navigation/fiu_account/address_map.dart';
import 'package:accessible_navigation/fiu_account/disability_choice.dart';
import 'package:accessible_navigation/fiu_account/profile_picker.dart';
import 'package:latlong2/latlong.dart' show LatLng;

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

  testWidgets('One tap applies the named profile and its saved destination', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 740);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    RouteChoice? choice;
    final api = AuthApi(
      MockClient((r) async {
        expect(r.url.queryParameters['summary'], 'true');
        expect(r.headers['authorization'], 'Bearer demo');
        return _json({
          'profile': {'favorite_area_id': 1, 'favorite_node_id': 8},
        });
      }),
    );
    addTearDown(api.client.close);
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () async {
                choice = await showProfilePicker(
                  context: ctx,
                  name: _user.name,
                  preferred: _user.profile,
                  places: const {8: 'West point'},
                  readFavourite: () => NavigationStore(api, _user).favourite(1),
                  onExpired: () {},
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await _tap(t, find.text('Open'));
    expect(find.text('West point'), findsOneWidget);
    expect(find.textContaining(_user.name), findsOneWidget);
    expect(find.byType(NavigationProfilePage), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    await _tap(t, _key('quick-wheelchair'));
    expect(choice?.destination, 8);
    expect(choice?.profile, 'wheelchair');
    await _tap(t, find.text('Open'));
    await _tap(t, _key('include-favourite'));
    await _tap(t, _key('quick-crutches'));
    expect(choice?.destination, isNull);
    expect(choice?.profile, 'crutches');
    expect(t.takeException(), isNull);
  });

  test('A favourite from a different campus cannot be applied', () async {
    final api = AuthApi(MockClient((r) async => _json({'profile': _data})));
    addTearDown(api.client.close);
    await expectLater(
      NavigationStore(api, _user).favourite(36),
      throwsA(isA<AuthFailure>()),
    );
  });

  test('Address pins round trip and existing text survives', () {
    const plain = 'FIU Campus, Girne';
    expect(ProfileAddress.parse(plain).encode(), plain);
    const p = ProfileAddress(plain, LatLng(35.329921, 33.361406));
    final read = ProfileAddress.parse(p.encode());
    expect(read.label, plain);
    expect(read.point?.latitude, closeTo(35.329921, 0.000001));
    expect(read.point?.longitude, closeTo(33.361406, 0.000001));
    expect(
      ProfileAddress.parse(ProfileAddress('', read.point).encode()).label,
      isEmpty,
    );
    expect(
      ProfileAddress.parse('Old [pin: 95.000000, 0.000000]').point,
      isNull,
    );
    expect(navigationFieldError('disability_type', ''), isNull);
  });

  testWidgets('Address map can return a tapped point without GPS or tiles', (
    t,
  ) async {
    LatLng? result;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.of(ctx).push<LatLng>(
                  MaterialPageRoute<LatLng>(
                    builder: (_) => const AddressMapPage(showTiles: false),
                  ),
                );
              },
              child: const Text('Map'),
            ),
          ),
        ),
      ),
    );
    await _tap(t, find.text('Map'));
    await t.tap(_key('address-map'));
    await t.pump(const Duration(milliseconds: 600));
    await t.pumpAndSettle();
    await _tap(t, _key('address-confirm'));
    expect(result, isNotNull);
    expect(result?.latitude, closeTo(35.329921, .001));
    expect(t.takeException(), isNull);
  });

  testWidgets('Existing custom disability can be kept, changed or cleared', (
    t,
  ) async {
    var value = 'Previously saved text';
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (_, update) => DisabilityChoice(
                value: value,
                onChanged: (next) => update(() => value = next),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text(value), findsOneWidget);
    await _tap(t, _key('nav-disability_type'));
    await _tap(t, _key('disability-choice-Wheelchair user'));
    expect(value, 'Wheelchair user');
    await _tap(t, _key('nav-disability_type'));
    await _tap(t, _key('disability-choice-'));
    expect(value, isEmpty);
    expect(t.takeException(), isNull);
  });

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
          onExpired: () {},
        ),
      ),
    );
    await t.pumpAndSettle();
    await _tap(t, _key('save-navigation'));
    expect(writes, 0);
    for (final entry in _data.entries) {
      if (entry.value is String && entry.key != 'disability_type') {
        final field = _key('nav-${entry.key}');
        await t.ensureVisible(field);
        await t.enterText(field, entry.value as String);
        await t.pumpAndSettle();
      }
    }
    await _tap(t, _key('save-navigation'));
    expect(stored?['phone'], _data['phone']);
    expect(stored?['disability_type'], '');
    expect(stored?.containsKey('user_id'), isFalse);
    expect(stored?['favorite_node_id'], isNull);
    await _tap(t, find.text('Remove navigation details'));
    await _tap(t, find.text('Remove'));
    expect(writes, 2);
    expect(stored, isNull);
    expect(t.takeException(), isNull);
  });
}
