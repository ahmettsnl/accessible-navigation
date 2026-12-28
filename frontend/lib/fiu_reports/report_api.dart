import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../fiu_pilot/api.dart';

const reportTypes = {
  'road_construction': 'Road construction',
  'road_damage': 'Road damage',
  'temporary_obstacle': 'Temporary obstacle',
};

class ReportError implements Exception {
  final String message;
  final bool expired;
  const ReportError(this.message, {this.expired = false});
  @override
  String toString() => message;
}

class Segment {
  final int id;
  final int near;
  final int other;
  const Segment(this.id, this.near, this.other);
}

class Report {
  final int id;
  final int? edge;
  final String type, status, description;
  const Report(this.id, this.edge, this.type, this.status, this.description);

  factory Report.read(dynamic row) {
    if (row is! Map || row['id'] is! int || row['status'] is! String) {
      throw const ReportError(
        'Unexpected report response. Check My reports before retrying.',
      );
    }
    return Report(
      row['id'] as int,
      row['edge_id'] is int ? row['edge_id'] as int : null,
      row['report_type']?.toString() ?? 'obstacle',
      row['status'] as String,
      row['description']?.toString() ?? '',
    );
  }

  String get label => reportTypes[type] ?? type.replaceAll('_', ' ');
  String get state =>
      const {
        'pending': 'Pending review',
        'approved': 'Approved',
        'resolved': 'Resolved',
        'rejected': 'Rejected',
        'expired': 'Expired',
      }[status] ??
      status;
}

class ReportApi {
  final PilotApi pilot;
  final String _token;
  ReportApi(this.pilot, this._token);

  Future<dynamic> _request(String path, {Map<String, dynamic>? body}) async {
    if (_token.trim().isEmpty) {
      throw const ReportError('Please sign in first.', expired: true);
    }
    final uri = Uri.parse(pilot.base.replaceFirst(RegExp(r'/+$'), '') + path);
    final headers = {
      'Authorization': 'Bearer $_token',
      'Accept': 'application/json',
    };
    final http.Response r;
    try {
      r =
          await (body == null
                  ? pilot.client.get(uri, headers: headers)
                  : pilot.client.post(
                      uri,
                      headers: {
                        ...headers,
                        'Content-Type': 'application/json; charset=utf-8',
                      },
                      body: jsonEncode(body),
                    ))
              .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const ReportError(
        'Request timed out. Check My reports before sending again.',
      );
    } on http.ClientException {
      throw const ReportError(
        'Connection lost. Check My reports before sending again.',
      );
    }
    if (r.statusCode == 401) {
      throw const ReportError('Session expired. Sign in again.', expired: true);
    }
    if (r.statusCode == 403) {
      throw const ReportError(
        'Your account does not have permission for this action.',
      );
    }
    if (r.statusCode == 429) {
      throw const ReportError('Too many requests. Try again later.');
    }
    if (r.statusCode == 422 || r.statusCode == 400 || r.statusCode == 404) {
      throw ReportError(
        'Check the selected segment and description (HTTP ${r.statusCode}).',
      );
    }
    if (r.statusCode != 200 && r.statusCode != 201) {
      throw ReportError(
        'Request failed (HTTP ${r.statusCode}). Check My reports before retrying.',
      );
    }
    try {
      return jsonDecode(utf8.decode(r.bodyBytes));
    } on FormatException {
      throw const ReportError(
        'Invalid response. Check My reports before retrying.',
      );
    }
  }

  Future<List<Segment>> segments(int near, Map<int, StopPoint> points) async {
    if (!points.containsKey(near)) {
      throw const ReportError('Choose a campus point.');
    }
    final rows = await _request('/edges?node_id=$near');
    if (rows is! List) {
      throw const ReportError('Could not read the segment list.');
    }
    final result = <int, Segment>{};
    for (final row in rows) {
      if (row is! Map || row['is_active'] == false) {
        continue;
      }
      final id = row['id'], a = row['start_node_id'], b = row['end_node_id'];
      if (id is! int ||
          id <= 0 ||
          a is! int ||
          b is! int ||
          a == b ||
          (near != a && near != b) ||
          !points.containsKey(a) ||
          !points.containsKey(b)) {
        continue;
      }
      result[id] = Segment(id, near, a == near ? b : a);
    }
    return result.values.toList();
  }

  Future<Report> submit(
    Segment segment,
    String type,
    String description,
  ) async {
    final text = description.trim();
    if (segment.id <= 0 ||
        !reportTypes.containsKey(type) ||
        text.length < 10 ||
        text.length > 500) {
      throw const ReportError(
        'Select a segment, a category and a description of 10–500 characters.',
      );
    }
    final row = await _request(
      '/reports',
      body: {
        'area_id': pilot.area,
        'edge_id': segment.id,
        'report_type': type,
        'description': text,
      },
    );
    final receipt = Report.read(row);
    if (receipt.status != 'pending' ||
        (receipt.edge != null && receipt.edge != segment.id)) {
      throw const ReportError(
        'Unexpected confirmation. Check My reports before sending again.',
      );
    }
    return receipt;
  }

  Future<List<Report>> mine() async {
    final rows = await _request('/reports/me');
    if (rows is! List) {
      throw const ReportError('Could not read your reports.');
    }
    return rows.map((row) => Report.read(row)).toList()
      ..sort((a, b) => b.id.compareTo(a.id));
  }
}
