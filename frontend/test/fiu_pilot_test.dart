import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// This package can be placed in Flutter projects with different names.
// ignore: avoid_relative_lib_imports
import '../lib/fiu_pilot/api.dart';

http.Response reply(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> node(
  int id, {
  int? floor,
  int area = 36,
  bool active = true,
}) => {
  'id': id,
  'name': 'Entrance $id',
  'area_id': area,
  'floor_id': floor,
  'is_active': active,
  'latitude': 35.33,
  'longitude': 33.36 + id * 0.00001,
};

void main() {
  final sample = [node(5), node(7), node(9)];
  PilotApi fake(http.Response response) => PilotApi(
    MockClient(
      (request) async => request.method == 'GET' ? reply(sample) : response,
    ),
    area: 36,
  );

  test('Load only active outdoor points', () async {
    final api = PilotApi(
      MockClient((request) async {
        expect(request.url.path, '/nodes');
        expect(request.url.queryParameters['area_id'], '36');
        return reply([
          ...sample,
          node(10, floor: 1),
          node(11, active: false),
          node(12, area: 1),
        ]);
      }),
      area: 36,
    );
    final result = await api.load();
    expect(result.keys, orderedEquals([5, 7, 9]));
    expect(result[5]!.name, 'Entrance 5');
  });

  test('Preserve profile, point order, distance and warning', () async {
    final api = PilotApi(
      MockClient((request) async {
        if (request.method == 'GET') {
          return reply(sample);
        }
        expect(request.method, 'POST');
        expect(request.url.path, '/routes/calculate');
        expect(jsonDecode(request.body), {
          'start_node_id': 9,
          'end_node_id': 5,
          'profile': 'crutches',
        });
        return reply({
          'node_ids': [9, 7, 5],
          'total_distance': 25.5,
          'warnings': [
            {'message': 'Construction'},
          ],
        });
      }),
      area: 36,
    );
    final result = await api.calculate(await api.load(), 9, 5, 'crutches');
    expect(result.points.map((p) => p.id), orderedEquals([9, 7, 5]));
    expect(result.metres, 25.5);
    expect(result.warnings.single, 'Construction');
  });

  test('No silent profile fallback', () async {
    final api = fake(reply({'detail': 'No suitable route found'}, 404));
    await expectLater(
      api.calculate(await api.load(), 5, 9, 'wheelchair'),
      throwsA(
        isA<PilotError>().having(
          (e) => e.message,
          'message',
          contains('No suitable route found'),
        ),
      ),
    );
  });

  test('Do not invent missing intermediate nodes', () async {
    final api = fake(
      reply({
        'node_ids': [5, 1000, 9],
        'total_distance': 20,
      }),
    );
    await expectLater(
      api.calculate(await api.load(), 5, 9, 'standard'),
      throwsA(isA<PilotError>()),
    );
  });

  test('Reject identical endpoints', () async {
    final api = fake(reply({}));
    await expectLater(
      api.calculate(await api.load(), 5, 5, 'standard'),
      throwsA(
        isA<PilotError>().having(
          (e) => e.message,
          'message',
          contains('different'),
        ),
      ),
    );
  });
}
