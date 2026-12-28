part of 'api.dart';

class RouteEstimate {
  const RouteEstimate({
    required this.kind,
    required this.path,
    required this.score,
    required this.gradeCost,
    required this.surfaceCost,
    required this.reportCost,
    required this.peak,
    required this.short,
    required this.missingWidths,
    required this.missingAccess,
  });
  final String kind;
  final Journey path;
  final double score, gradeCost, surfaceCost, reportCost, peak;
  final int short, missingWidths, missingAccess;
  String get title => switch (kind) {
    'best_score' => 'Lowest score',
    'shortest' => 'Shortest',
    _ => 'Alternative',
  };
}

extension EstimateApi on PilotApi {
  Future<List<RouteEstimate>> estimates(
    Map<int, StopPoint> points,
    int a,
    int b,
    String profile, {
    RoutePreferences preferences = const RoutePreferences(),
  }) async {
    final body = _routeBody(points, a, b, profile, preferences: preferences)
      ..['acknowledge_unverified'] = true;
    final data = await _request('/routes/estimated', body);
    const invalid = PilotError('Invalid estimate. Refresh the campus map.');
    if (data is! Map ||
        data['mode'] != 'estimated' ||
        data['access_verified'] != false ||
        data['profile'] != profile) {
      throw invalid;
    }
    final options = data['options'];
    if (options is! List || options.isEmpty || options.length > 3) {
      throw invalid;
    }
    final result = <RouteEstimate>[];
    final paths = <String>{};
    final kinds = <String>{};
    for (final item in options) {
      if (item is! Map) throw invalid;
      final kind = item['kind'];
      if (kind is! String ||
          !const {'best_score', 'shortest', 'alternative'}.contains(kind) ||
          (result.isEmpty && kind != 'best_score') ||
          !kinds.add(kind)) {
        throw invalid;
      }
      final warnings = item['warnings'];
      if (warnings is! List ||
          warnings.any((w) => w is! Map || w['message'] is! String)) {
        throw invalid;
      }
      final path = _parseJourney(points, a, b, item);
      final ids = path.points.map((p) => p.id);
      if (ids.toSet().length != ids.length || !paths.add(ids.join(','))) {
        throw invalid;
      }
      double number(String key) {
        final v = item[key];
        if (v is! num || !v.isFinite || v < 0) throw invalid;
        return v.toDouble();
      }

      int count(String key) {
        final v = item[key];
        if (v is! int || v < 0 || v >= path.points.length) throw invalid;
        return v;
      }

      final grade = number('grade_cost'),
          surface = number('surface_cost'),
          reports = number('report_cost'),
          score = number('score');
      if ((score - path.metres - grade - surface - reports).abs() > 0.001 ||
          (result.isNotEmpty && score < result.first.score)) {
        throw invalid;
      }
      result.add(
        RouteEstimate(
          kind: kind,
          path: path,
          score: score,
          gradeCost: grade,
          surfaceCost: surface,
          reportCost: reports,
          peak: number('max_section_grade'),
          short: count('short_sections'),
          missingWidths: count('widths_unknown'),
          missingAccess: count('wheelchair_unknown'),
        ),
      );
    }
    return result;
  }
}
