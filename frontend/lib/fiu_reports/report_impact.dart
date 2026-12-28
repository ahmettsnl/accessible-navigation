import '../fiu_pilot/api.dart' show profiles;

const partialTypes = {'road_damage', 'temporary_obstacle'};
const obstacleTypes = {
  ...partialTypes,
  'blocked_road',
  'road_construction',
  'broken_elevator',
  'blocked_ramp',
};

enum ImpactMode {
  full('full_block', 'Block for everyone'),
  selected('profile_block', 'Block selected profiles'),
  penalty('cost_penalty', 'Increase route cost');

  const ImpactMode(this.code, this.label);
  final String code, label;
}

class ReportImpact {
  final ImpactMode mode;
  final Set<String> affected;
  final double? multiplier;

  const ReportImpact.full()
    : mode = ImpactMode.full,
      affected = const {},
      multiplier = null;
  ReportImpact(this.mode, Iterable<String> profiles, {this.multiplier})
    : affected = Set.unmodifiable(profiles);

  bool get valid {
    if (mode == ImpactMode.full) {
      return affected.isEmpty && multiplier == null;
    }
    if (affected.isEmpty || !affected.every(profiles.containsKey)) {
      return false;
    }
    final m = multiplier;
    return mode == ImpactMode.selected
        ? m == null
        : m != null && m.isFinite && m > 1 && m <= 10;
  }

  bool allowed(String type) =>
      valid &&
      (mode == ImpactMode.full ? obstacleTypes : partialTypes).contains(type);

  Map<String, dynamic> toJson() {
    if (!valid) {
      throw StateError('Invalid routing rule');
    }
    return {
      'impact_type': mode.code,
      if (affected.isNotEmpty)
        'affected_profiles': profiles.keys.where(affected.contains).toList(),
      if (multiplier != null) 'cost_multiplier': multiplier,
    };
  }

  static ReportImpact? read(dynamic data) {
    if (data is! Map) {
      return null;
    }
    final names = data['affected_profiles'] ?? const [];
    final value = data['cost_multiplier'];
    if (names is! List ||
        names.any((v) => v is! String) ||
        names.toSet().length != names.length ||
        (value != null && value is! num)) {
      return null;
    }
    for (final mode in ImpactMode.values) {
      if (mode.code == data['impact_type']) {
        final result = ReportImpact(
          mode,
          names.cast<String>(),
          multiplier: (value as num?)?.toDouble(),
        );
        return result.valid ? result : null;
      }
    }
    return null;
  }

  bool matches(ReportImpact? other) =>
      other != null &&
      mode == other.mode &&
      multiplier == other.multiplier &&
      affected.length == other.affected.length &&
      affected.containsAll(other.affected);

  String get summary {
    if (mode == ImpactMode.full) {
      return 'Blocked connection';
    }
    final names = profiles.keys
        .where(affected.contains)
        .map((key) => profiles[key]!)
        .join(', ');
    if (mode == ImpactMode.selected) {
      return 'Blocked for $names';
    }
    return 'Route cost ×$multiplier for $names';
  }
}
