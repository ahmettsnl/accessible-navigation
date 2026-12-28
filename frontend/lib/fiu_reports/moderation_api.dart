import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../fiu_pilot/api.dart';
import 'report_api.dart';
import 'report_impact.dart';

class ReviewItem {
  final Report report;
  final int area;
  final ReportImpact? impact;
  const ReviewItem(this.report, this.area, [this.impact]);
  bool get markedTest =>
      report.description.trimLeft().toUpperCase().startsWith('DEMO TEST -');

  factory ReviewItem.read(dynamic data) {
    final report = Report.read(data);
    final area = data['area_id'];
    if (area is! int) {
      throw const ReportError('Missing report area.');
    }
    return ReviewItem(report, area, ReportImpact.read(data['routing_impact']));
  }

  List<String> get actions => switch (report.status) {
    'pending' => [
      if (!markedTest && report.edge != null && report.edge! > 0) 'approved',
      'rejected',
    ],
    'approved' => ['resolved'],
    _ => [],
  };
}

class ModerationApi {
  final PilotApi pilot;
  final String _token;
  ModerationApi(this.pilot, this._token);

  Future<dynamic> _request(String path, {Map<String, dynamic>? patch}) async {
    if (_token.trim().isEmpty) {
      throw const ReportError('Please sign in first.', expired: true);
    }
    final uri = Uri.parse(pilot.base.replaceFirst(RegExp(r'/+$'), '') + path);
    final headers = {
      'Authorization': 'Bearer $_token',
      'Accept': 'application/json',
    };
    final http.Response response;
    try {
      response =
          await (patch == null
                  ? pilot.client.get(uri, headers: headers)
                  : pilot.client.patch(
                      uri,
                      headers: {
                        ...headers,
                        'Content-Type': 'application/json; charset=utf-8',
                      },
                      body: jsonEncode(patch),
                    ))
              .timeout(const Duration(seconds: 18));
    } on TimeoutException {
      throw const ReportError(
        'Request timed out. Refresh the list before trying again.',
      );
    } on http.ClientException {
      throw const ReportError(
        'Connection lost. Refresh the list before trying again.',
      );
    }
    if (response.statusCode == 401) {
      throw const ReportError('Session expired. Sign in again.', expired: true);
    }
    if (response.statusCode == 403) {
      throw const ReportError('Administrator permission is required.');
    }
    if (response.statusCode == 409) {
      throw const ReportError(
        'The report status changed. Refresh before reviewing it.',
      );
    }
    if (response.statusCode == 429) {
      throw const ReportError('Too many requests. Try again later.');
    }
    if (response.statusCode != 200) {
      throw ReportError(
        'Review request failed (HTTP ${response.statusCode}). Refresh the list before trying again.',
      );
    }
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const ReportError(
        'Invalid response. Refresh the list before trying again.',
      );
    }
  }

  Future<List<ReviewItem>> list() async {
    final data = await _request('/admin/reports?area_id=${pilot.area}');
    if (data is! List) {
      throw const ReportError('Could not read the review queue.');
    }
    final items = data
        .map(ReviewItem.read)
        .where((item) => item.area == pilot.area)
        .toList();
    items.sort((a, b) {
      int order(ReviewItem item) => item.report.status == 'pending'
          ? 0
          : item.report.status == 'approved'
          ? 1
          : 2;
      final rank = order(a).compareTo(order(b));
      return rank == 0 ? b.report.id.compareTo(a.report.id) : rank;
    });
    return items;
  }

  Future<ReviewItem> review(
    ReviewItem item,
    String status,
    String note, {
    ReportImpact? impact,
  }) async {
    if ((impact != null &&
            (status != 'approved' || !impact.allowed(item.report.type))) ||
        item.area != pilot.area ||
        !item.actions.contains(status) ||
        note.trim().length < 5 ||
        note.trim().length > 500) {
      throw const ReportError(
        'Choose an allowed action and write a review note (5–500 characters).',
      );
    }
    final id = item.report.id;
    final result = ReviewItem.read(
      await _request(
        '/admin/reports/$id',
        patch: {
          'status': status,
          if (status == 'approved') 'edge_id': item.report.edge,
          if (impact != null) 'routing_impact': impact.toJson(),
          'review_note': note.trim(),
        },
      ),
    );
    if (result.report.id != id ||
        result.area != item.area ||
        (status == 'approved' && result.report.edge != item.report.edge) ||
        (impact != null && !impact.matches(result.impact)) ||
        result.report.status != status) {
      throw const ReportError(
        'Unexpected review response. Refresh before trying again.',
      );
    }
    return result;
  }
}
