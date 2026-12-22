import 'dart:math' as math;
import 'package:latlong2/latlong.dart' show LatLng;
import '../fiu_pilot/api.dart';

enum CampusMove { start, left, right, back, arrive }

class CampusLeg {
  final CampusMove move;
  final List<LatLng> path;
  final double metres;
  const CampusLeg(this.move, this.path, this.metres);
  String get heading {
    final angle = _bearing(path[0], path[1]);
    return const [
      'north',
      'northeast',
      'east',
      'southeast',
      'south',
      'southwest',
      'west',
      'northwest',
    ][(angle / 45).round() % 8];
  }

  String instruction(String destination) {
    if (move == CampusMove.arrive) return 'End of route · $destination';
    final action = switch (move) {
      CampusMove.start => 'Head $heading',
      CampusMove.left => 'Turn left',
      CampusMove.right => 'Turn right',
      CampusMove.back => 'Turn around',
      CampusMove.arrive => '',
    };
    return '$action · about ${metres < 1 ? "<1" : metres.round()} m';
  }
}

// Local tangent plane for short campus segments. Bearings increase clockwise.
(double, double) _vector(LatLng a, LatLng b) => (
  (b.longitude - a.longitude) *
      math.cos((a.latitude + b.latitude) * math.pi / 360),
  b.latitude - a.latitude,
);
double _bearing(LatLng a, LatLng b) {
  final (x, y) = _vector(a, b);
  return math.atan2(x, y) * 180 / math.pi;
}

List<CampusLeg> campusLegs(Journey route) {
  final points = <LatLng>[];
  final lengths = <double>[];
  for (final point in route.points) {
    final p = point.position;
    if (points.isNotEmpty) {
      final (x, y) = _vector(points.last, p);
      final d = math.sqrt(x * x + y * y);
      if (d == 0) continue;
      lengths.add(d);
    }
    points.add(p);
  }
  if (points.isEmpty) return const [];
  final result = <CampusLeg>[];
  if (lengths.isNotEmpty) {
    final scale = route.metres / lengths.reduce((a, b) => a + b);
    var first = 0;
    var move = CampusMove.start;
    var distance = 0.0;
    var heading = _bearing(points.first, points[1]);
    for (var i = 0; i < lengths.length; i++) {
      final angle = _bearing(points[i], points[i + 1]);
      final change = (angle - heading + 180) % 360 - 180;
      if (change.abs() >= 35) {
        result.add(
          CampusLeg(move, points.sublist(first, i + 1), distance * scale),
        );
        first = i;
        distance = 0;
        move = change.abs() >= 160
            ? CampusMove.back
            : change > 0
            ? CampusMove.right
            : CampusMove.left;
        heading = angle;
      }
      distance += lengths[i];
    }
    result.add(CampusLeg(move, points.sublist(first), distance * scale));
  }
  result.add(CampusLeg(CampusMove.arrive, [points.last], 0));
  return result;
}
