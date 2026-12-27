import 'dart:math' as math;
import 'package:latlong2/latlong.dart';
import 'survey_data.dart' as data;
import 'mobility_samples.dart';

enum PathKind { campus, pedestrian, service, steps, around }

int previewProfileIndex(String profile) {
  final name = profile.trim().toLowerCase().replaceAll('_', ' ');
  final i = mobilitySamples.indexWhere((s) => s.label.toLowerCase() == name);
  return i < 0 ? mobilitySamples.indexWhere((s) => s.label == 'Standard') : i;
}

/// Sum the segments along the line. The map provides no vertical rise.
double mappedMetres(List<LatLng> line) {
  const rad = math.pi / 180;
  var total = 0.0;
  for (var i = 1; i < line.length; i++) {
    final a = line[i - 1];
    final b = line[i];
    final dy = math.sin((b.latitude - a.latitude) * rad / 2);
    final dx = math.sin((b.longitude - a.longitude) * rad / 2);
    final h =
        dy * dy +
        math.cos(a.latitude * rad) * math.cos(b.latitude * rad) * dx * dx;
    total += 12742000 * math.asin(math.sqrt(h.clamp(0.0, 1.0)));
  }
  return total;
}

class PreviewPath {
  const PreviewPath(this.kind, this.index, this.points);
  final PathKind kind;
  final int index;
  final List<LatLng> points;
  String get id => '${kind.name}-$index';
  String get name => switch (kind) {
    PathKind.campus => 'Campus road ${index + 1}',
    PathKind.pedestrian => 'Footpath ${index + 1}',
    PathKind.service => 'Nearby service road ${index + 1}',
    PathKind.steps => 'Mapped steps',
    PathKind.around => 'Four nearby footpaths',
  };
  String get metres => switch (kind) {
    PathKind.steps => data.stairsLength,
    PathKind.around => data.detourLength,
    _ => mappedMetres(points).toStringAsFixed(1),
  };
  String assessment(int profile) {
    final s = mobilitySamples[profile];
    return switch (kind) {
      PathKind.campus => s.campus,
      PathKind.steps => s.stairs,
      PathKind.around => s.other,
      _ => 'Outside the campus route network. No profile assessment available.',
    };
  }
}

/// Each entry is a single mapped line, except for the grouped Girne footpaths.
List<PreviewPath> previewPaths({
  required bool girne,
  required bool services,
  required bool alternative,
}) {
  if (girne) {
    return [
      const PreviewPath(PathKind.steps, 0, data.steps),
      if (alternative) const PreviewPath(PathKind.around, 0, data.detour),
    ];
  }
  return [
    for (final e in data.pilotLines.asMap().entries)
      PreviewPath(PathKind.campus, e.key, e.value),
    for (final e in data.pedestrianLines.asMap().entries)
      PreviewPath(PathKind.pedestrian, e.key, e.value),
    if (services)
      for (final e in data.serviceLines.asMap().entries)
        PreviewPath(PathKind.service, e.key, e.value),
  ];
}
