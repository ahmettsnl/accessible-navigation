import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'route_preferences.dart';

const profiles = {
  'standard': 'Standard',
  'wheelchair': 'Wheelchair',
  'crutches': 'Crutches',
  'limited_mobility': 'Limited mobility',
};

class PilotError implements Exception {
  final String message;
  const PilotError(this.message);
  @override
  String toString() => message;
}

class StopPoint {
  final int id;
  final String name;
  final LatLng position;
  const StopPoint(this.id, this.name, this.position);
  String get label =>
      name.isEmpty || name.startsWith('OSM') ? 'Point #$id' : '$name · #$id';
}

class Journey {
  final List<StopPoint> points;
  final double metres;
  final List<String> warnings;
  const Journey(this.points, this.metres, this.warnings);
}

class RouteOption {
  const RouteOption(this.kind, this.journey);
  final String kind;
  final Journey journey;

  String get label => switch (kind) {
    'recommended' => 'Recommended',
    'shortest' => 'Shortest',
    _ => 'Alternative',
  };
}

class PilotApi {
  final http.Client client;
  final int area;
  final String base;
  PilotApi(
    this.client, {
    this.area = const int.fromEnvironment('AREA_ID', defaultValue: 36),
    this.base = const String.fromEnvironment(
      'API_URL',
      defaultValue: 'http://127.0.0.1:8000',
    ),
  });

  Future<dynamic> _request(String path, [Map<String, dynamic>? body]) async {
    final uri = Uri.parse('${base.replaceFirst(RegExp(r'/+$'), '')}$path');
    final http.Response response;
    try {
      response =
          await (body == null
                  ? client.get(uri)
                  : client.post(
                      uri,
                      headers: {'Content-Type': 'application/json'},
                      body: jsonEncode(body),
                    ))
              .timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw const PilotError('Request timed out. Try again.');
    } on http.ClientException {
      throw const PilotError(
        'Cannot reach the API. Check the server address and CORS settings.',
      );
    }
    if (response.statusCode == 429) {
      throw const PilotError('Request limit reached. Try again later.');
    }
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw PilotError('Invalid JSON response (HTTP ${response.statusCode}).');
    }
    if (response.statusCode == 422 &&
        body?.containsKey('preferences') == true) {
      throw const PilotError(
        'The server rejected the route request. Check your preferences and limits (HTTP 422).',
      );
    }
    if (response.statusCode == 404 &&
        body != null &&
        data is Map &&
        data['detail'] == 'No suitable route found') {
      if (body.containsKey('preferences')) {
        throw const PilotError(
          'No suitable route found for this profile and these preferences. Path data may be incomplete.',
        );
      }
      throw const PilotError(
        'No suitable route found for this profile. Accessibility information may be incomplete.',
      );
    }
    if (response.statusCode != 200) {
      throw PilotError('HTTP ${response.statusCode} · $path request failed.');
    }
    return data;
  }

  Future<Map<int, StopPoint>> load() async {
    final data = await _request('/nodes?area_id=$area');
    if (data is! List) {
      throw const PilotError('Expected a list of points.');
    }
    final points = <int, StopPoint>{};
    for (final n in data) {
      if (n is! Map ||
          n['area_id'] != area ||
          n['is_active'] != true ||
          n['floor_id'] != null) {
        continue;
      }
      final id = n['id'], lat = n['latitude'], lon = n['longitude'];
      if (id is! int ||
          lat is! num ||
          lon is! num ||
          lat.abs() > 90 ||
          lon.abs() > 180) {
        continue;
      }
      points[id] = StopPoint(
        id,
        n['name']?.toString() ?? '',
        LatLng(lat.toDouble(), lon.toDouble()),
      );
    }
    if (points.length < 2) {
      throw PilotError(
        'Not enough outdoor points in area $area. Check the FIU database.',
      );
    }
    return points;
  }

  Map<String, Object> _routeBody(
    Map<int, StopPoint> points,
    int a,
    int b,
    String profile, {
    RoutePreferences preferences = const RoutePreferences(),
  }) {
    if (a == b ||
        !points.containsKey(a) ||
        !points.containsKey(b) ||
        !profiles.containsKey(profile)) {
      throw const PilotError(
        'Select two different points and a valid profile.',
      );
    }
    final Map<String, Object> filters;
    try {
      filters = preferences.toJson();
    } on FormatException catch (e) {
      throw PilotError(e.message);
    }
    return {
      'start_node_id': a,
      'end_node_id': b,
      'profile': profile,
      if (filters.isNotEmpty) 'preferences': filters,
    };
  }

  Future<Journey> calculate(
    Map<int, StopPoint> points,
    int a,
    int b,
    String profile, {
    RoutePreferences preferences = const RoutePreferences(),
  }) async {
    final body = _routeBody(points, a, b, profile, preferences: preferences);
    final data = await _request('/routes/calculate', body);
    return _parseJourney(points, a, b, data);
  }

  Future<List<RouteOption>> alternatives(
    Map<int, StopPoint> points,
    int a,
    int b,
    String profile, {
    RoutePreferences preferences = const RoutePreferences(),
  }) async {
    final body = _routeBody(points, a, b, profile, preferences: preferences);
    final items = await _request('/routes/alternatives', body);
    const invalid = PilotError('Invalid route options. Refresh the map.');
    if (items is! List || items.isEmpty || items.length > 3) {
      throw invalid;
    }
    final result = <RouteOption>[];
    final paths = <String>{};
    const allowed = {'recommended', 'shortest', 'alternative'};
    final kinds = <String>{};
    for (final item in items) {
      if (item is! Map) {
        throw invalid;
      }
      final kind = item['kind'];
      final route = item['route'];
      if (kind is! String ||
          !allowed.contains(kind) ||
          (result.isEmpty && kind != 'recommended') ||
          !kinds.add(kind) ||
          route is! Map ||
          route['profile'] != profile) {
        throw invalid;
      }
      final journey = _parseJourney(points, a, b, route);
      final ids = journey.points.map((point) => point.id);
      if (ids.toSet().length != ids.length || !paths.add(ids.join(','))) {
        throw invalid;
      }
      result.add(RouteOption(kind, journey));
    }
    return result;
  }

  Journey _parseJourney(
    Map<int, StopPoint> points,
    int a,
    int b,
    dynamic data,
  ) {
    if (data is! Map) {
      throw const PilotError('Invalid route response.');
    }
    final ids = data['node_ids'], metres = data['total_distance'];
    if (ids is! List ||
        ids.length < 2 ||
        ids.first != a ||
        ids.last != b ||
        ids.any((id) => id is! int || !points.containsKey(id)) ||
        metres is! num ||
        !metres.isFinite ||
        metres <= 0) {
      throw const PilotError('Route points do not match. Refresh the map.');
    }
    final warnings = data['warnings'];
    return Journey(
      [for (final id in ids) points[id]!],
      metres.toDouble(),
      [
        if (warnings is List)
          for (final w in warnings)
            (w is Map ? w['message'] ?? w['description'] ?? w : w).toString(),
      ],
    );
  }
}
