import 'dart:convert';
import 'package:accessible_navigation/fiu_account/account.dart';
import 'package:accessible_navigation/fiu_account/auth_api.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const original = Session(
  'mock-token',
  'user@example.com',
  'Demo User',
  'User',
  'standard',
);
const saved = {
  'email': 'user@example.com',
  'full_name': 'Demo User',
  'mobility_profile': 'wheelchair',
  'role': 'user',
};

http.Response reply(Object data, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(data)), status);

void main() {
  test(
    'PATCH sends changed fields only and GET confirms the saved profile',
    () async {
      final methods = <String>[];
      final api = AuthApi(
        MockClient((request) async {
          methods.add(request.method);
          expect(request.url.path, '/auth/me');
          expect(request.headers['authorization'], 'Bearer mock-token');
          if (request.method == 'PATCH') {
            expect(jsonDecode(utf8.decode(request.bodyBytes)), {
              'mobility_profile': 'wheelchair',
            });
            return http.Response('', 204);
          }
          return reply(saved);
        }),
      );
      final session = await api.updateProfile(
        original,
        ' Demo User ',
        'wheelchair',
      );
      expect(methods, ['PATCH', 'GET']);
      expect(session.profile, 'wheelchair');
      expect(session.role, 'User');
    },
  );

  test('A name change preserves the saved mobility profile', () async {
    final api = AuthApi(
      MockClient((request) async {
        if (request.method == 'PATCH') {
          expect(jsonDecode(utf8.decode(request.bodyBytes)), {
            'full_name': 'Deniz Şen',
          });
        }
        return reply({
          ...saved,
          'full_name': 'Deniz Şen',
          'mobility_profile': 'standard',
        });
      }),
    );
    final updated = await api.updateProfile(
      original,
      ' Deniz Şen ',
      'standard',
    );
    expect(updated.name, 'Deniz Şen');
    expect(updated.profile, 'standard');
  });

  test('Invalid or unchanged edits cause no network requests', () async {
    var calls = 0;
    final api = AuthApi(
      MockClient((request) async {
        calls++;
        return reply(saved);
      }),
    );
    expect(
      await api.updateProfile(original, original.name, 'standard'),
      same(original),
    );
    await expectLater(
      api.updateProfile(original, ' ', 'standard'),
      throwsA(isA<AuthFailure>()),
    );
    await expectLater(
      api.updateProfile(original, 'Name', 'other'),
      throwsA(isA<AuthFailure>()),
    );
    expect(calls, 0);
  });

  test('Do not confirm an update when readback differs', () async {
    final api = AuthApi(MockClient((request) async => reply(saved)));
    await expectLater(
      api.updateProfile(original, original.name, 'crutches'),
      throwsA(isA<AuthFailure>()),
    );
  });

  for (final code in [401, 403, 422, 429, 500]) {
    test('HTTP $code is handled without exposing server details', () async {
      final api = AuthApi(
        MockClient((request) async => reply({'detail': 'private-value'}, code)),
      );
      await expectLater(
        api.updateProfile(original, original.name, 'wheelchair'),
        throwsA(
          isA<AuthFailure>()
              .having((e) => e.expired, 'expired', code == 401)
              .having(
                (e) => e.message,
                'message',
                isNot(contains('private-value')),
              ),
        ),
      );
    });
  }

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('Cancel then save a new default profile at ${size.width}', (
      t,
    ) async {
      await t.binding.setSurfaceSize(size);
      addTearDown(() => t.binding.setSurfaceSize(null));
      var writes = 0;
      final api = AuthApi(
        MockClient((request) async {
          if (request.method == 'PATCH') {
            writes++;
          }
          return reply(saved);
        }),
      );
      Session? user = original;
      await t.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, update) => AccountPage(
              api: api,
              session: user,
              onSession: (next) => update(() => user = next),
              onMap: () {},
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(String key) async {
        final item = find.byKey(ValueKey(key));
        await t.ensureVisible(item);
        await t.pumpAndSettle();
        await t.tap(item);
        await t.pumpAndSettle();
      }

      await tap('editProfile');
      await tap('edit-crutches');
      await tap('cancelProfile');
      expect(writes, 0);
      expect(user!.profile, 'standard');
      await tap('editProfile');
      await tap('edit-wheelchair');
      await tap('saveProfile');
      expect(writes, 1);
      expect(find.text('Profile saved.'), findsOneWidget);
      expect(user!.profile, 'wheelchair');
      expect(t.takeException(), isNull);
    });
  }
}
