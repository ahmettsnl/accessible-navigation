import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '../fiu_pilot/api.dart';
import 'report_api.dart';

class PublicObstacle {
  final int id;
  final int? edge;
  final String type, description, impact;
  final LatLng? position;
  const PublicObstacle(
    this.id,
    this.edge,
    this.type,
    this.description,
    this.impact,
    this.position,
  );
  String get label => reportTypes[type] ?? type.replaceAll('_', ' ');
}

class PublicReportsApi {
  final PilotApi pilot;
  PublicReportsApi(this.pilot);

  Future<dynamic> _get(String path) async {
    final uri = Uri.parse(pilot.base.replaceFirst(RegExp(r'/+$'), '') + path);
    try {
      final r = await pilot.client
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 12));
      if (r.statusCode != 200) {
        throw ReportError(
          'Could not load obstacle data (HTTP ${r.statusCode}).',
        );
      }
      return jsonDecode(utf8.decode(r.bodyBytes));
    } on TimeoutException {
      throw const ReportError('Obstacle request timed out.');
    } on http.ClientException {
      throw const ReportError('Could not connect to obstacle data.');
    } on FormatException {
      throw const ReportError('Invalid obstacle response.');
    }
  }

  // The public API returns only approved, unexpired reports. Do not fetch
  // a private report to fill public fields, even when signed in.
  Future<List<PublicObstacle>> load(Map<int, StopPoint> points) async {
    final rows = await _get('/reports/public?area_id=${pilot.area}');
    if (rows is! List) {
      throw const ReportError('Could not read public reports.');
    }
    final positions = <int, LatLng?>{};
    final result = <int, PublicObstacle>{};
    for (final row in rows) {
      if (row is! Map ||
          row['id'] is! int ||
          (row['status'] != null && row['status'] != 'approved') ||
          (row['area_id'] != null && row['area_id'] != pilot.area)) {
        continue;
      }
      final id = row['id'] as int;
      final edge = row['edge_id'] is int ? row['edge_id'] as int : null;
      if (edge != null && edge > 0 && !positions.containsKey(edge)) {
        LatLng? position;
        try {
          final data = await _get('/edges/$edge');
          if (data is Map && data['id'] == edge && data['is_active'] != false) {
            final a = points[data['start_node_id']]?.position;
            final b = points[data['end_node_id']]?.position;
            if (a != null && b != null) {
              position = LatLng(
                (a.latitude + b.latitude) / 2,
                (a.longitude + b.longitude) / 2,
              );
            }
          }
        } on ReportError {
          // Keep the approved report visible in the list, but do not guess a location.
        }
        positions[edge] = position;
      }
      final raw = row['routing_impact'];
      final String impact = raw is Map
          ? switch (raw['impact_type']) {
              'full_block' => 'Blocked connection',
              'profile_block' => 'Blocked for selected mobility profiles',
              'cost_penalty' =>
                'Increased route cost for selected mobility profiles',
              _ => 'Routing impact evaluated by the server',
            }
          : 'Routing impact evaluated by the server';
      result[id] = PublicObstacle(
        id,
        edge,
        row['report_type']?.toString() ?? 'obstacle',
        row['description']?.toString() ?? '',
        impact,
        positions[edge],
      );
    }
    return result.values.toList()..sort((a, b) => b.id.compareTo(a.id));
  }
}
