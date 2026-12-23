import 'dart:async';
import 'dart:convert';

import 'package:accessible_navigation/fiu_campus/campus_weather.dart';
import 'package:accessible_navigation/fiu_campus/weather_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

final instant = DateTime.utc(2026, 12, 23, 21, 15);

Map<String, dynamic> sample({
  DateTime? at,
  num code = 0,
  int day = 1,
  double? mm = 0,
}) {
  final time = (at ?? instant).millisecondsSinceEpoch ~/ 1000;
  final hour = time - time % 3600;
  return {
    'utc_offset_seconds': 7200,
    'current_units': {'temperature_2m': '°C', 'precipitation': 'mm'},
    'current': {
      'time': time,
      'temperature_2m': 17.3,
      'weather_code': code,
      'is_day': day,
      'precipitation': mm,
    },
    'hourly_units': {'precipitation_probability': '%'},
    'hourly': {
      'time': [for (var i = 0; i < 5; i++) hour + i * 3600],
      'precipitation_probability': [98, 0, 65, null, 70],
    },
  };
}

void main() {
  test(
    'Only public FIU coordinates are sent, without authentication',
    () async {
      final client = MockClient((req) async {
        expect(req.method, 'GET');
        expect(req.url.scheme, 'https');
        expect(req.url.host, 'api.open-meteo.com');
        expect(req.url.path, '/v1/forecast');
        expect(req.url.queryParameters['latitude'], '35.329921');
        expect(req.url.queryParameters['longitude'], '33.361406');
        expect(req.url.queryParameters['timeformat'], 'unixtime');
        expect(req.url.queryParameters['current'], contains('weather_code'));
        expect(req.url.queryParameters.containsKey('profile'), isFalse);
        expect(req.headers.containsKey('authorization'), isFalse);
        expect(req.body, isEmpty);
        return http.Response.bytes(utf8.encode(jsonEncode(sample())), 200);
      });
      addTearDown(client.close);
      final result = await fetchCampusWeather(client, now: instant);
      expect(result.temperature, 17.3);
      expect(result.condition, 'Sunny');
    },
  );

  test('Daylight switches clear conditions to a night label', () {
    expect(
      CampusWeather.parse(sample(day: 0), instant).condition,
      'Clear night',
    );
    expect(
      CampusWeather.parse(sample(code: 1.0), instant).condition,
      'Mostly sunny',
    );
    expect(
      CampusWeather.parse(sample(code: 2), instant).condition,
      'Partly cloudy',
    );
    expect(CampusWeather.parse(sample(code: 3), instant).condition, 'Overcast');
  });

  test('Precipitation and hazard codes have distinct labels', () {
    expect(Sky.fromCode(45), Sky.fog);
    expect(Sky.fromCode(53), Sky.drizzle);
    expect(Sky.fromCode(63), Sky.rain);
    expect(Sky.fromCode(82), Sky.showers);
    expect(Sky.fromCode(67), Sky.freezing);
    expect(Sky.fromCode(75), Sky.snow);
    for (final code in [95, 96, 97, 99]) {
      expect(Sky.fromCode(code), Sky.storm);
    }
    expect(Sky.fromCode(123), Sky.unknown);
  });

  test('Wet weather advice respects the active profile', () {
    final rain = CampusWeather.parse(sample(code: 61, mm: null), instant);
    expect(rain.guidance('wheelchair'), contains('ramps'));
    expect(rain.guidance('crutches'), contains('Crutch tips'));
    expect(rain.guidance('limited_mobility'), contains('rest points'));
    expect(rain.guidance('standard'), contains('steps'));
    expect(
      CampusWeather.parse(sample(), instant).guidance('wheelchair'),
      isNull,
    );
    expect(
      CampusWeather.parse(sample(mm: 0.3), instant).guidance('wheelchair'),
      isNotNull,
    );
  });

  test(
    'Forecast skips elapsed windows and handles local midnight and nulls',
    () {
      final data = CampusWeather.parse(sample(), instant);
      expect(data.localClock(data.atUtc), '23:15');
      expect(data.outlook.map((w) => w.percent), [0, 65, null]);
      expect(data.localClock(data.outlook.first.endUtc), '00:00');
    },
  );

  test('Missing or malformed hourly arrays do not hide current conditions', () {
    final json = sample()..remove('hourly');
    expect(CampusWeather.parse(json, instant).outlook, isEmpty);
    json['hourly'] = {
      'time': [1],
      'precipitation_probability': [],
    };
    expect(CampusWeather.parse(json, instant).outlook, isEmpty);
  });

  test('Stale and future estimates are rejected', () {
    for (final age in [45, 3600, -6]) {
      final value = sample(at: instant.subtract(Duration(minutes: age)));
      expect(() => CampusWeather.parse(value, instant), throwsFormatException);
    }
  });

  test(
    'Invalid temperature units, timestamps and missing observations fail closed',
    () {
      for (final broken in [
        sample()..remove('current'),
        sample()..remove('utc_offset_seconds'),
        sample()..['current_units'] = {'temperature_2m': '°F'},
        sample(code: 1.5),
        sample(day: 2),
        sample()..['current'] = {'time': null},
      ]) {
        expect(
          () => CampusWeather.parse(broken, instant),
          throwsFormatException,
        );
      }
    },
  );

  test('Rate limiting and broken responses are handled', () async {
    for (final status in [429, 500, 200]) {
      final client = MockClient(
        (_) async => http.Response('unavailable', status),
      );
      addTearDown(client.close);
      await expectLater(fetchCampusWeather(client), throwsFormatException);
    }
  });

  testWidgets('The compact button does not open weather on its own', (t) async {
    t.view.devicePixelRatio = 1.0;
    t.view.physicalSize = const Size(320, 600);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: WeatherButton(profile: 'wheelchair')),
      ),
    );
    final button = find.byWidgetPredicate(
      (widget) =>
          widget is IconButton &&
          widget.tooltip == 'FIU weather' &&
          widget.onPressed != null,
      description: 'Enabled compact weather button',
    );
    expect(button, findsOneWidget);
    expect(find.byType(WeatherPanel), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Retry replaces the error with a profile-specific weather card', (
    t,
  ) async {
    var count = 0;
    await t.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeatherPanel(
            profile: 'crutches',
            reader: () async {
              if (count++ == 0) {
                throw TimeoutException('test');
              }
              final now = DateTime.now();
              return CampusWeather.parse(sample(at: now, code: 81), now);
            },
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Weather unavailable'), findsOneWidget);
    await t.tap(find.text('Try weather again'));
    await t.pumpAndSettle();
    expect(find.text('Rain showers'), findsOneWidget);
    expect(find.textContaining('Crutch tips'), findsOneWidget);
    expect(find.text('17.3 °C'), findsOneWidget);
    expect(find.text('Weather by Open-Meteo'), findsOneWidget);
    expect(find.text('65%'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(count, 2);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Closing before a response does not update a disposed panel', (
    t,
  ) async {
    final request = Completer<CampusWeather>();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeatherPanel(profile: 'standard', reader: () => request.future),
        ),
      ),
    );
    await t.pumpWidget(const SizedBox.shrink());
    request.completeError(TimeoutException('test'));
    await t.pump();
    expect(t.takeException(), isNull);
  });
}
