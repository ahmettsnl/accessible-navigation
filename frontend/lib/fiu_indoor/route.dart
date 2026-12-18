import '../app_text.dart';
import 'dart:ui' show Offset;
import 'data.dart';

// A separate, illustrative graph. All costs use image pixels.
List<Offset> corridorPath(Level floor, Offset start, Offset end) {
  final graph = <Offset, List<Offset>>{};
  for (final (a, b) in corridors[floor]!) {
    (graph[a] ??= []).add(b);
    (graph[b] ??= []).add(a);
  }
  if (!graph.containsKey(start) || !graph.containsKey(end)) {
    return [];
  }
  final open = {start};
  final best = {start: 0.0};
  final prev = <Offset, Offset>{};
  while (open.isNotEmpty) {
    final u = open.reduce((a, b) => best[a]! <= best[b]! ? a : b);
    open.remove(u);
    if (u == end) {
      final result = [end];
      while (result.last != start) {
        result.add(prev[result.last]!);
      }
      return result.reversed.toList();
    }
    for (final v in graph[u]!) {
      final value = best[u]! + (v - u).distance;
      if (value < (best[v] ?? double.infinity)) {
        best[v] = value;
        prev[v] = u;
        open.add(v);
      }
    }
  }
  return [];
}

Place lift(Level level) => places.singleWhere(
  (p) => p.floor == level && p.name == AppText.centralLift,
);

// Right-hand shaft symbols are only a visual match between plans.
// The two lower-floor offsets are existing corridor points near the symbols.
const rightLift = <Level, Offset>{
  Level.lower: Offset(1354, 798),
  Level.ground: Offset(1315, 800),
  Level.first: Offset(1301, 792),
};

Map<Level, List<Offset>> preview(Place from, Place to) {
  if (from == to) {
    return {};
  }
  if (from.floor == to.floor) {
    final path = corridorPath(from.floor, from.at, to.at);
    return path.isEmpty ? {} : {from.floor: path};
  }

  // Keep the original central transfer for ground/basement trips.
  // On the first floor, only use a lift reachable in the selected wing.
  final hasFirst = from.floor == Level.first || to.floor == Level.first;
  final transfers = [
    (lift(from.floor).at, lift(to.floor).at),
    if (hasFirst) (rightLift[from.floor]!, rightLift[to.floor]!),
  ];
  for (final (entry, exit) in transfers) {
    final start = corridorPath(from.floor, from.at, entry);
    if (start.isEmpty) {
      continue;
    }
    final end = corridorPath(to.floor, exit, to.at);
    if (end.isNotEmpty) {
      return {from.floor: start, to.floor: end};
    }
  }
  return {};
}
