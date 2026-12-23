import 'dart:convert';

import 'package:http/http.dart' as http;

// The endpoint receives the fixed campus centre only. No device coordinates,
// profile, route, application API client or account token is used here.
final campusWeatherUri = Uri.https('api.open-meteo.com', '/v1/forecast', {
  'latitude': '35.329921',
  'longitude': '33.361406',
  'current': 'temperature_2m,weather_code,is_day,precipitation',
  'hourly': 'precipitation_probability',
  'forecast_hours': '5',
  'temperature_unit': 'celsius',
  'precipitation_unit': 'mm',
  'timeformat': 'unixtime',
  'timezone': 'auto',
});

enum Sky {
  clear,
  mostlyClear,
  partlyCloudy,
  overcast,
  fog,
  drizzle,
  rain,
  showers,
  freezing,
  snow,
  storm,
  unknown;

  static Sky fromCode(int code) => switch (code) {
    0 => clear,
    1 => mostlyClear,
    2 => partlyCloudy,
    3 => overcast,
    45 || 48 => fog,
    51 || 53 || 55 => drizzle,
    56 || 57 || 66 || 67 => freezing,
    61 || 63 || 65 => rain,
    71 || 73 || 75 || 77 || 85 || 86 => snow,
    80 || 81 || 82 => showers,
    95 || 96 || 97 || 99 => storm,
    _ => unknown,
  };

  String label(bool day) => switch (this) {
    Sky.clear => day ? 'Sunny' : 'Clear night',
    Sky.mostlyClear => day ? 'Mostly sunny' : 'Mostly clear',
    Sky.partlyCloudy => 'Partly cloudy',
    Sky.overcast => 'Overcast',
    Sky.fog => 'Fog',
    Sky.drizzle => 'Drizzle',
    Sky.rain => 'Rain',
    Sky.showers => 'Rain showers',
    Sky.freezing => 'Freezing precipitation',
    Sky.snow => 'Snow',
    Sky.storm => 'Thunderstorm',
    Sky.unknown => 'Conditions unavailable',
  };
}

typedef RainWindow = ({DateTime endUtc, int? percent});

class CampusWeather {
  const CampusWeather._(
    this.temperature,
    this.sky,
    this.day,
    this.precipitation,
    this.atUtc,
    this.offset,
    this.outlook,
  );

  final double temperature;
  final Sky sky;
  final bool day;
  final double? precipitation;
  final DateTime atUtc;
  final Duration offset;
  final List<RainWindow> outlook;

  DateTime get expires => atUtc.add(const Duration(minutes: 45));
  String get condition => sky.label(day);

  String localClock(DateTime instant) {
    final time = instant.toUtc().add(offset);
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(time.hour)}:${two(time.minute)}';
  }

  String? guidance(String profile) {
    if (sky == Sky.storm) {
      return 'Thunderstorms may affect outdoor travel. Check local alerts before leaving.';
    }
    if (sky == Sky.freezing || sky == Sky.snow) {
      return 'Snow or ice may affect grip on paths, ramps and crossings.';
    }
    final wet =
        (precipitation ?? 0) > 0 ||
        sky == Sky.drizzle ||
        sky == Sky.rain ||
        sky == Sky.showers;
    if (wet) {
      return switch (profile) {
        'wheelchair' =>
          'Wet ramps may reduce traction. Check ramp surfaces and standing water near kerbs.',
        'crutches' =>
          'Crutch tips may slip on wet tiles. Check entrances and handrails.',
        'limited_mobility' =>
          'Wet paving may be slippery. Check rest points and covered entrances.',
        _ => 'Wet paving and steps may be slippery near entrances.',
      };
    }
    if (sky == Sky.fog) {
      return 'Visibility may be reduced at crossings and driveways.';
    }
    return null;
  }

  factory CampusWeather.parse(Object? body, DateTime now) {
    const invalid = FormatException('Invalid campus weather data');
    if (body is! Map) {
      throw invalid;
    }
    final current = body['current'];
    final units = body['current_units'];
    final zone = body['utc_offset_seconds'];
    if (current is! Map ||
        units is! Map ||
        units['temperature_2m'] != '°C' ||
        zone is! int ||
        zone.abs() > 50400) {
      throw invalid;
    }
    final temp = current['temperature_2m'];
    final stamp = current['time'];
    final code = current['weather_code'];
    final daylight = current['is_day'];
    final amount = current['precipitation'];
    if (temp is! num ||
        !temp.isFinite ||
        temp < -80 ||
        temp > 65 ||
        stamp is! int ||
        stamp < 0 ||
        stamp > 4102444800 ||
        code is! num ||
        !code.isFinite ||
        code < 0 ||
        code > 999 ||
        code != code.toInt() ||
        (daylight != 0 && daylight != 1)) {
      throw invalid;
    }
    final at = DateTime.fromMillisecondsSinceEpoch(stamp * 1000, isUtc: true);
    final age = now.toUtc().difference(at);
    if (age >= const Duration(minutes: 45) ||
        age < const Duration(minutes: -5)) {
      throw const FormatException('Weather time is out of range');
    }
    final double? mm =
        units['precipitation'] == 'mm' &&
            amount is num &&
            amount.isFinite &&
            amount >= 0
        ? amount.toDouble()
        : null;

    // Each probability covers the hour ending at its timestamp.
    final windows = <RainWindow>[];
    final hourly = body['hourly'];
    final hourlyUnits = body['hourly_units'];
    if (hourly is Map &&
        hourlyUnits is Map &&
        hourlyUnits['precipitation_probability'] == '%') {
      final ends = hourly['time'];
      final values = hourly['precipitation_probability'];
      if (ends is List && values is List && ends.length == values.length) {
        var last = stamp;
        for (var i = 0; i < ends.length && windows.length < 3; i++) {
          final end = ends[i];
          if (end is! int || end <= last || end > stamp + 10800) {
            continue;
          }
          final value = values[i];
          final probability =
              value is num && value.isFinite && value >= 0 && value <= 100
              ? value.round()
              : null;
          windows.add((
            endUtc: DateTime.fromMillisecondsSinceEpoch(
              end * 1000,
              isUtc: true,
            ),
            percent: probability,
          ));
          last = end;
        }
      }
    }
    return CampusWeather._(
      temp.toDouble(),
      Sky.fromCode(code.toInt()),
      daylight == 1,
      mm,
      at,
      Duration(seconds: zone),
      List<RainWindow>.unmodifiable(windows),
    );
  }
}

Future<CampusWeather> fetchCampusWeather(
  http.Client client, {
  DateTime? now,
}) async {
  final reply = await client
      .get(campusWeatherUri)
      .timeout(const Duration(seconds: 10));
  if (reply.statusCode != 200 || reply.bodyBytes.length > 100000) {
    throw const FormatException('Weather service unavailable');
  }
  return CampusWeather.parse(
    jsonDecode(utf8.decode(reply.bodyBytes)),
    now ?? DateTime.now(),
  );
}
