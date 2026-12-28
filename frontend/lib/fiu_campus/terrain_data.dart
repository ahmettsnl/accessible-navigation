// Approximate heights from the FIU archiMap road mesh, 28 Dec 2026.
// Map data © OpenStreetMap contributors, ODbL. See FIU_44_Terrain.md.
// Keys are local to this snapshot. Never send them to the server.
import '../fiu_pilot/api.dart' show StopPoint;

const terrainPoints = {
  1: (
    label: 'Uğur Mumcu Blvd · west',
    lat: 35.3304283,
    lon: 33.3611042,
    height: 24.992113,
  ),
  2: (
    label: 'FIU west side · north',
    lat: 35.3300739,
    lon: 33.3610758,
    height: 24.875624,
  ),
  3: (
    label: 'FIU west side · middle',
    lat: 35.3297925,
    lon: 33.3610687,
    height: 25.005191,
  ),
  4: (
    label: 'FIU west side · south',
    lat: 35.3296066,
    lon: 33.3610517,
    height: 24.983991,
  ),
  5: (
    label: 'West road · south end',
    lat: 35.3294139,
    lon: 33.3610304,
    height: 25.122783,
  ),
  6: (
    label: 'Uğur Mumcu Blvd · east',
    lat: 35.3304403,
    lon: 33.3620228,
    height: 25.966376,
  ),
  7: (
    label: 'Car park · south junction',
    lat: 35.3298808,
    lon: 33.3619170,
    height: 26.585392,
  ),
  8: (
    label: 'Car park · southwest corner',
    lat: 35.3299225,
    lon: 33.3617222,
    height: 26.148523,
  ),
  9: (
    label: 'Car park · west bend',
    lat: 35.3299653,
    lon: 33.3616819,
    height: 25.965436,
  ),
  10: (
    label: 'Car park · northwest corner',
    lat: 35.3302882,
    lon: 33.3617344,
    height: 25.669750,
  ),
  11: (
    label: 'FIU front · centre',
    lat: 35.3302840,
    lon: 33.3613907,
    height: 25.028508,
  ),
  12: (
    label: 'FIU front · west corner',
    lat: 35.3302824,
    lon: 33.3610901,
    height: 24.900268,
  ),
  13: (
    label: 'East road · south end',
    lat: 35.3294677,
    lon: 33.3619863,
    height: 27.542231,
  ),
  14: (
    label: 'East road · middle',
    lat: 35.3297282,
    lon: 33.3620140,
    height: 26.943272,
  ),
  15: (
    label: 'East road · parking bend',
    lat: 35.3297734,
    lon: 33.3620012,
    height: 26.907985,
  ),
  16: (
    label: 'Car park · northeast corner',
    lat: 35.3302739,
    lon: 33.3620020,
    height: 25.956080,
  ),
  17: (
    label: 'Car park · south bend west',
    lat: 35.3298880,
    lon: 33.3619373,
    height: 26.618229,
  ),
  18: (
    label: 'Car park · south bend east',
    lat: 35.3299119,
    lon: 33.3619559,
    height: 26.604020,
  ),
  19: (
    label: 'Car park · south bend middle',
    lat: 35.3298994,
    lon: 33.3619521,
    height: 26.626599,
  ),
  20: (
    label: 'Car park · east bend',
    lat: 35.3299280,
    lon: 33.3619586,
    height: 26.559263,
  ),
};

const terrainLinks = <(int, int, double)>[
  (1, 12, 16.24),
  (12, 2, 23.17),
  (2, 3, 31.23),
  (3, 4, 20.68),
  (4, 5, 21.47),
  (9, 8, 6.0),
  (8, 7, 18.31),
  (7, 17, 2.01),
  (17, 19, 1.85),
  (19, 18, 1.43),
  (18, 20, 1.8),
  (16, 6, 18.56),
  (10, 9, 36.14),
  (12, 11, 27.33),
  (11, 10, 31.25),
  (20, 16, 38.58),
  (7, 15, 14.16),
  (15, 14, 5.15),
  (14, 13, 29.01),
  (10, 16, 24.38),
];

// IDs change on reimport. Only match a known position.
int? snapshotPoint(StopPoint? point) {
  if (point == null) return null;
  for (final entry in terrainPoints.entries) {
    final p = entry.value;
    if ((point.position.latitude - p.lat).abs() < 0.000001 &&
        (point.position.longitude - p.lon).abs() < 0.000001) {
      return entry.key;
    }
  }
  return null;
}

class TerrainLeg {
  const TerrainLeg(this.from, this.to, this.metres);
  final int from, to;
  final double metres;
  double get rise => terrainPoints[to]!.height - terrainPoints[from]!.height;
  double get grade => 100 * rise / metres;
}

class TerrainPath {
  TerrainPath(List<TerrainLeg> path) : legs = List.unmodifiable(path);
  final List<TerrainLeg> legs;
  double get metres => legs.fold<double>(0, (sum, s) => sum + s.metres);
  double get rise => legs.fold<double>(0, (sum, s) => sum + s.rise);
  double get grade => rise * 100 / metres;
}

// This fixed 20-point snapshot has just one cycle. Show both simple
// paths when present, ordered by length. No routing or access decisions.
List<TerrainPath> terrainPaths(int start, int end) {
  final found = <TerrainPath>[];
  if (start == end ||
      !terrainPoints.containsKey(start) ||
      !terrainPoints.containsKey(end)) {
    return found;
  }
  final seen = <int>{start};
  final legs = <TerrainLeg>[];
  void visit(int here) {
    if (here == end) {
      found.add(TerrainPath(legs));
      return;
    }
    for (final (a, b, length) in terrainLinks) {
      if (a != here && b != here) continue;
      final next = a == here ? b : a;
      if (!seen.add(next)) continue;
      legs.add(TerrainLeg(here, next, length));
      visit(next);
      legs.removeLast();
      seen.remove(next);
    }
  }

  visit(start);
  return found..sort((a, b) => a.metres.compareTo(b.metres));
}
