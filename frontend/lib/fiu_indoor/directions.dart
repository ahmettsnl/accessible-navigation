import 'dart:ui' show Offset;
import '../app_text.dart';
import 'data.dart';
import 'route.dart';

enum Move { start, exit, left, right, lift, arrive }

class IndoorStep {
  final Level floor;
  final Move move;
  final String text;
  final List<Offset> segment;
  const IndoorStep(this.floor, this.move, this.text, this.segment);
}

String indoorHint(String profile) => switch (profile) {
  'wheelchair' => 'Check door widths, turning space and lift access.',
  'crutches' => 'Check handrails and floor surfaces before travel.',
  'limited_mobility' => 'Check rest points and lift availability.',
  _ => 'Distances are based on the floor plan.',
};

bool fewerByDefault(String profile) =>
    profile == 'wheelchair' || profile == 'crutches';

// All current corridors are horizontal or vertical. Screen y increases down.
int _heading(Offset d) =>
    d.dx.abs() > d.dy.abs() ? (d.dx > 0 ? 0 : 2) : (d.dy > 0 ? 1 : 3);

typedef _State = (Offset, int);
typedef _Cost = (int, double);

bool _less(_Cost a, _Cost b) => a.$1 < b.$1 || (a.$1 == b.$1 && a.$2 < b.$2);

// Dijkstra with arrival direction as part of the state. Minimise the
// number of bends, then drawing length. Never add edges to the plan.
List<Offset> _lowTurnPath(Level level, List<Offset> original) {
  if (original.length < 3) {
    return original;
  }
  final graph = <Offset, List<Offset>>{};
  for (final (a, b) in corridors[level]!) {
    (graph[a] ??= []).add(b);
    (graph[b] ??= []).add(a);
  }
  final first = (original.first, -1);
  final open = {first};
  final scores = <_State, _Cost>{first: (0, 0.0)};
  final previous = <_State, _State>{};
  while (open.isNotEmpty) {
    var u = open.reduce((a, b) => _less(scores[b]!, scores[a]!) ? b : a);
    open.remove(u);
    if (u.$1 == original.last) {
      final path = [u.$1];
      while (u != first) {
        u = previous[u]!;
        path.add(u.$1);
      }
      return path.reversed.toList();
    }
    final cost = scores[u]!;
    for (final p in graph[u.$1]!) {
      final vector = p - u.$1;
      final direction = _heading(vector);
      final v = (p, direction);
      final bend = u.$2 == -1 || u.$2 == direction ? 0 : 1;
      final next = (cost.$1 + bend, cost.$2 + vector.distance);
      if (scores[v] == null || _less(next, scores[v]!)) {
        previous[v] = u;
        scores[v] = next;
        open.add(v);
      }
    }
  }
  return original;
}

// Keep the transfer pair and the explicitly disconnected wings from preview().
Map<Level, List<Offset>> indoorPath(
  Place from,
  Place to, {
  required bool fewerTurns,
}) {
  final normal = preview(from, to);
  if (!fewerTurns) {
    return normal;
  }
  return normal.map(
    (level, points) => MapEntry(level, _lowTurnPath(level, points)),
  );
}

List<IndoorStep> indoorSteps(
  Place from,
  Place to,
  Map<Level, List<Offset>> path,
) {
  if (path.isEmpty || from == to || path.values.any((v) => v.isEmpty)) {
    return [];
  }
  final first = path[from.floor]!;
  final second = path[to.floor]!;
  final liftName = first.last == rightLift[from.floor]
      ? AppText.wingLift
      : AppText.centralLift;
  final result = <IndoorStep>[];
  void describe(Level level, List<Offset> points, bool afterLift) {
    if (points.length < 2) {
      return;
    }
    final runs = <(int, List<Offset>)>[];
    for (var i = 1; i < points.length; i++) {
      final delta = points[i] - points[i - 1];
      if (delta == Offset.zero) {
        continue;
      }
      final h = _heading(delta);
      if (runs.isEmpty || runs.last.$1 != h) {
        runs.add((h, [points[i - 1]]));
      }
      runs.last.$2.add(points[i]);
    }
    // Ignore tiny drawing offsets between two aligned legs in spoken text
    // only. Keep every vertex in the highlighted polyline.
    var j = 1;
    while (j + 1 < runs.length) {
      final middle = runs[j].$2;
      if (runs[j - 1].$1 == runs[j + 1].$1 &&
          (middle.first - middle.last).distance <= 3) {
        runs[j - 1].$2
          ..addAll(middle.skip(1))
          ..addAll(runs[j + 1].$2.skip(1));
        runs.removeRange(j, j + 2);
      } else {
        j++;
      }
    }
    for (var i = 0; i < runs.length; i++) {
      final (h, segment) = runs[i];
      const sides = ['right', 'bottom', 'left', 'top'];
      final side = 'toward the ${sides[h]} of the plan';
      if (i == 0) {
        final origin = afterLift ? 'Exit $liftName' : 'Start at ${from.name}';
        result.add(
          IndoorStep(
            level,
            afterLift ? Move.exit : Move.start,
            '$origin. Follow the highlighted path $side.',
            segment,
          ),
        );
      } else {
        final right = (h - runs[i - 1].$1) % 4 == 1;
        final direction = right ? 'right' : 'left';
        result.add(
          IndoorStep(
            level,
            right ? Move.right : Move.left,
            'Turn $direction and continue $side.',
            segment,
          ),
        );
      }
    }
  }

  describe(from.floor, first, false);
  if (from.floor != to.floor) {
    result.add(
      IndoorStep(
        from.floor,
        Move.lift,
        'Take $liftName to ${to.floor.label}. Check access and service first.',
        [first.last],
      ),
    );
    describe(to.floor, second, true);
  }
  result.add(
    IndoorStep(to.floor, Move.arrive, 'Destination: ${to.name}.', [to.at]),
  );
  return result;
}
