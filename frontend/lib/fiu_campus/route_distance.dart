import 'dart:math' as math;

typedef WatchPoint = ({double lat, double lon});
typedef MetrePoint = ({double x, double y});

// Local tangent plane for the compact FIU pilot. Coordinates in metres,
// east and north of the first route point. No map or network dependency.
class RouteShape {
  RouteShape(List<WatchPoint> points)
    : origin = points.first,
      eastScale = _degree * math.cos(points.first.lat * math.pi / 180) {
    path = points.map(project).toList(growable: false);
  }
  static const _degree = 6371000 * math.pi / 180;
  final WatchPoint origin;
  final double eastScale;
  late final List<MetrePoint> path;

  MetrePoint project(WatchPoint p) =>
      (x: (p.lon - origin.lon) * eastScale, y: (p.lat - origin.lat) * _degree);

  double distance(MetrePoint p) {
    var best = _gap(p, path.first);
    for (var i = 1; i < path.length; i++) {
      final a = path[i - 1], b = path[i];
      final dx = b.x - a.x, dy = b.y - a.y;
      final length2 = dx * dx + dy * dy;
      if (length2 == 0) {
        continue;
      }
      final t = (((p.x - a.x) * dx + (p.y - a.y) * dy) / length2)
          .clamp(0.0, 1.0)
          .toDouble();
      best = math.min(best, _gap(p, (x: a.x + dx * t, y: a.y + dy * t)));
    }
    return best;
  }

  double toEnd(MetrePoint p) => _gap(p, path.last);

  double _gap(MetrePoint p, MetrePoint q) {
    final x = p.x - q.x, y = p.y - q.y;
    return math.sqrt(x * x + y * y);
  }

  // The northernmost vertex guarantees the sample is beyond every segment.
  List<MetrePoint> samples() {
    final top = path.reduce((a, b) => a.y >= b.y ? a : b);
    return [
      path.first,
      (x: top.x, y: top.y + 32),
      (x: top.x, y: top.y + 36),
      top,
      path.last,
    ];
  }
}

enum WatchStatus { uncertain, close, checking, away, nearEnd }

class RouteSignal {
  static const lifetime = Duration(seconds: 20);
  DateTime? _latest, _suspect;
  bool _away = false;

  static bool usable(double accuracy, DateTime stamp, DateTime now) =>
      accuracy.isFinite &&
      accuracy > 0 &&
      accuracy <= 20 &&
      !stamp.isAfter(now.add(const Duration(seconds: 2))) &&
      now.difference(stamp) < lifetime;

  void loseSignal() {
    _suspect = null;
    _away = false;
  }

  // Ignore duplicate and out-of-order updates. Two independent readings
  // and different entry/exit limits avoid flipping at the boundary.
  WatchStatus? update({
    required double distance,
    required double toEnd,
    required double accuracy,
    required DateTime stamp,
    required DateTime now,
  }) {
    if (_latest != null && !stamp.isAfter(_latest!)) {
      return null;
    }
    if (!usable(accuracy, stamp, now) ||
        !distance.isFinite ||
        !toEnd.isFinite) {
      loseSignal();
      return WatchStatus.uncertain;
    }
    if (_latest != null && stamp.difference(_latest!) >= lifetime) {
      loseSignal();
    }
    _latest = stamp;
    if (distance <= 10) {
      _away = false;
    }
    if (distance > 15 + accuracy) {
      _suspect ??= stamp;
      if (stamp.difference(_suspect!) >= const Duration(seconds: 2)) {
        _away = true;
      }
    } else {
      _suspect = null;
    }
    if (_away) {
      return WatchStatus.away;
    }
    if (_suspect != null) {
      return WatchStatus.checking;
    }
    if (accuracy <= 8 && toEnd <= 8) {
      return WatchStatus.nearEnd;
    }
    return distance <= 15 ? WatchStatus.close : WatchStatus.uncertain;
  }
}
