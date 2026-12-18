import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:accessible_navigation/fiu_indoor/data.dart';
import 'package:accessible_navigation/fiu_indoor/route.dart';
import 'package:accessible_navigation/fiu_indoor/main.dart' as app;

Place named(String name) => places.singleWhere((p) => p.name == name);

bool inOfficeWing(Place p) =>
    p.floor == Level.first &&
    (p.name.startsWith('AS ') || p.name == 'Right wing lift');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('82 places on three floors', () {
    expect(const app.Shell(), isA<app.Shell>());
    expect(places.map((p) => p.title).toSet(), hasLength(82));
    expect(places.where((p) => p.floor == Level.ground), hasLength(17));
    expect(places.where((p) => p.floor == Level.lower), hasLength(25));
    expect(places.where((p) => p.floor == Level.first), hasLength(40));
  });

  test('PNG and WebP assets load with the expected dimensions', () async {
    for (final level in Level.values) {
      final data = await rootBundle.load(level.asset);
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      try {
        final image = (await codec.getNextFrame()).image;
        try {
          expect(image.width, 2048, reason: level.asset);
          expect(image.height, 1447, reason: level.asset);
        } finally {
          image.dispose();
        }
      } finally {
        codec.dispose();
      }
    }
  });

  test('No path to the same point', () {
    for (final p in places) {
      expect(preview(p, p), isEmpty);
    }
  });

  test('Ground and basement example still works', () {
    final result = preview(named('Pastry Shop'), named('Library'));
    expect(result[Level.ground]!.last, lift(Level.ground).at);
    expect(result[Level.lower]!.first, lift(Level.lower).at);
  });

  test('CR 129 and Conference Hall II are on one floor', () {
    final result = preview(named('CR 129'), named('Conference Hall II'));
    expect(result.keys, orderedEquals([Level.first]));
    expect(result[Level.first]!.length, greaterThan(2));
  });

  test('The pastry shop and CR 129 use the central lift', () {
    final result = preview(named('Pastry Shop'), named('CR 129'));
    expect(result[Level.ground]!.last, lift(Level.ground).at);
    expect(result[Level.first]!.first, lift(Level.first).at);
  });

  test('AS offices use the right wing lift', () {
    final result = preview(named('AS 111'), named('Library'));
    expect(result[Level.first]!.last, rightLift[Level.first]);
    expect(result[Level.lower]!.first, rightLift[Level.lower]);
    expect(
      preview(named('AS 111'), named('AS 138')).keys,
      orderedEquals([Level.first]),
    );
  });

  test('No direct route through the steps', () {
    expect(preview(named('CR 129'), named('AS 138')), isEmpty);
    expect(preview(named('AS 111'), named('International Office')), isEmpty);
  });

  test(
    'Correct endpoints and missing connections for every pair',
    () {
      for (final a in places) {
        for (final b in places) {
          if (a == b) {
            continue;
          }
          final paths = preview(a, b);
          final reason = '${a.title} → ${b.title}';
          if (a.floor == Level.first &&
              b.floor == Level.first &&
              inOfficeWing(a) != inOfficeWing(b)) {
            expect(paths, isEmpty, reason: reason);
            continue;
          }
          expect(paths.length, a.floor == b.floor ? 1 : 2, reason: reason);
          expect(paths[a.floor]!.first, a.at, reason: reason);
          expect(paths[b.floor]!.last, b.at, reason: reason);
        }
      }
    },
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
