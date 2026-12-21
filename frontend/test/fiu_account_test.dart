import 'dart:convert';
import 'package:accessible_navigation/fiu_account/auth_api.dart';
import 'package:accessible_navigation/fiu_account/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response jsonReply(Object value, [int status = 200]) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(value)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

const address = 'demo@example.com';
const pass = 'Test +&% password';
const person = {
  'id': 42,
  'full_name': 'Deniz Şen',
  'email': address,
  'role': 'user',
  'mobility_profile': 'wheelchair',
};
const authReply = {'access_token': 'mock-only'};

void main() {
  test('Registration fields and Unicode text', () async {
    final api = AuthApi(
      MockClient((req) async {
        expect(req.method, 'POST');
        expect(req.url.path, '/auth/register');
        expect(jsonDecode(utf8.decode(req.bodyBytes)), {
          'email': address,
          'full_name': 'Deniz Şen',
          'password': pass,
          'mobility_profile': 'crutches',
        });
        return jsonReply(person, 201);
      }),
    );
    await api.register(' Deniz Şen ', ' $address ', pass, 'crutches');
  });

  test('Form login and bearer profile request', () async {
    final api = AuthApi(
      MockClient((req) async {
        if (req.url.path == '/auth/login') {
          expect(req.bodyFields, {'username': address, 'password': pass});
          expect(req.headers['authorization'], isNull);
          return jsonReply(authReply);
        }
        expect(req.url.path, '/auth/me');
        expect(req.method, 'GET');
        expect(req.headers['authorization'], 'Bearer mock-only');
        return jsonReply(person);
      }),
    );
    final session = await api.login(address, pass);
    expect(session.name, 'Deniz Şen');
    expect(session.profile, 'wheelchair');
    expect(session.role, 'User');
  });

  test('No retry for invalid credentials', () async {
    var count = 0;
    final api = AuthApi(
      MockClient((req) async {
        count++;
        return jsonReply({'detail': 'invalid'}, 401);
      }),
    );
    await expectLater(api.login(address, pass), throwsA(isA<AuthFailure>()));
    expect(count, 1);
  });

  test('Retry as JSON only on 422', () async {
    var count = 0;
    final api = AuthApi(
      MockClient((req) async {
        if (req.url.path == '/auth/me') {
          return jsonReply(person);
        }
        count++;
        if (count == 1) {
          return jsonReply({}, 422);
        }
        expect(jsonDecode(utf8.decode(req.bodyBytes)), {
          'email': address,
          'password': pass,
        });
        return jsonReply(authReply);
      }),
    );
    expect((await api.login(address, pass)).email, address);
    expect(count, 2);
  });

  test('Do not fetch a profile without a token', () async {
    final api = AuthApi(MockClient((req) async => jsonReply({})));
    await expectLater(api.login(address, pass), throwsA(isA<AuthFailure>()));
  });

  test('Detect expired sessions', () async {
    final api = AuthApi(MockClient((req) async => jsonReply({}, 401)));
    await expectLater(
      api.me('expired'),
      throwsA(isA<AuthFailure>().having((e) => e.expired, 'expired', true)),
    );
  });

  test('Registration errors hide passwords and raw data', () async {
    final api = AuthApi(
      MockClient(
        (req) async => jsonReply({
          'detail': [
            {
              'loc': ['body', 'password'],
              'input': pass,
            },
          ],
        }, 422),
      ),
    );
    await expectLater(
      api.register('Deniz', address, pass, 'standard'),
      throwsA(
        isA<AuthFailure>().having(
          (e) => e.message,
          'message',
          allOf(contains('password'), isNot(contains(pass))),
        ),
      ),
    );
  });

  test('Handle rate limits', () async {
    final api = AuthApi(MockClient((req) async => http.Response('', 429)));
    await expectLater(
      api.login(address, pass),
      throwsA(
        isA<AuthFailure>().having(
          (e) => e.message,
          'message',
          contains('Try again later'),
        ),
      ),
    );
  });

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets(
      'Guest, registration, login, profile and logout • ${size.width}',
      (t) async {
        await t.binding.setSurfaceSize(size);
        addTearDown(() => t.binding.setSurfaceSize(null));
        final calls = <String>[];
        final auth = MockClient((req) async {
          calls.add(req.url.path);
          if (req.url.path == '/auth/login') {
            return jsonReply(authReply);
          }
          return jsonReply(person);
        });
        final map = MockClient(
          (req) async => jsonReply(
            req.url.path == '/reports/public'
                ? []
                : [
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
                  ],
          ),
        );
        await t.pumpWidget(
          MaterialApp(
            home: AccountShell(
              authClient: auth,
              mapClient: map,
              showTiles: false,
            ),
          ),
        );
        await t.pumpAndSettle();
        Finder field(String key) => find.byKey(ValueKey(key));
        Future<void> tap(Finder f) async {
          await t.ensureVisible(f);
          await t.pumpAndSettle();
          await t.tap(f);
          await t.pumpAndSettle();
        }

        expect(find.text('Plan your route'), findsOneWidget);
        expect(calls, isEmpty);
        await tap(find.text('Account'));
        await tap(field('switchMode'));
        await t.enterText(field('fullName'), 'Deniz Şen');
        await t.enterText(field('email'), address);
        await t.enterText(field('password'), pass);
        await t.enterText(field('confirm'), 'x');
        await tap(field('submitAccount'));
        expect(find.text('Passwords must match.'), findsOneWidget);
        expect(calls, isEmpty);
        await t.enterText(field('confirm'), pass);
        await tap(field('submitAccount'));
        expect(find.textContaining('Account created'), findsOneWidget);
        expect(
          t.widget<TextFormField>(field('email')).controller!.text,
          address,
        );
        expect(
          t.widget<TextFormField>(field('password')).controller!.text,
          isEmpty,
        );
        await t.enterText(field('password'), pass);
        await tap(field('submitAccount'));
        expect(find.text('Deniz Şen'), findsOneWidget);
        expect(calls, ['/auth/register', '/auth/login', '/auth/me']);
        await tap(find.text('Back to campus'));
        Finder selected(String key) => find.descendant(
          of: field(key),
          matching: find.byIcon(Icons.check_circle),
        );
        expect(selected('wheelchair'), findsOneWidget);
        await tap(find.text('Account'));
        await tap(find.text('Sign out'));
        expect(find.text('Deniz Şen'), findsNothing);
        await tap(find.text('Continue as a guest'));
        expect(selected('standard'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }
}
