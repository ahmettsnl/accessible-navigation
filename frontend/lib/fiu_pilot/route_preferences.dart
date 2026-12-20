/// Optional additions to the server's mobility rules for this campus search.
/// Unselected constraints are omitted to preserve the server's default policy.
class RoutePreferences {
  final bool avoidStairs;
  final bool avoidSteepSlopes;
  final bool avoidRoughSurfaces;
  final double? maxSlope;
  final double? minWidth;

  const RoutePreferences({
    this.avoidStairs = false,
    this.avoidSteepSlopes = false,
    this.avoidRoughSurfaces = false,
    this.maxSlope,
    this.minWidth,
  });

  static double? parseLimit(String raw, {required bool slope}) {
    final text = raw.trim().replaceAll(',', '.');
    if (text.isEmpty) {
      return null;
    }
    final value = double.tryParse(text);
    if (!RegExp(r'^(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)$').hasMatch(text) ||
        value == null ||
        !value.isFinite ||
        value < 0 ||
        (!slope && value == 0)) {
      throw FormatException(
        slope
            ? 'Enter a slope of 0 or more, or leave blank.'
            : 'Enter a width above 0, or leave blank.',
      );
    }
    return value;
  }

  Map<String, Object> toJson() {
    final slope = maxSlope, width = minWidth;
    if (slope != null && (!slope.isFinite || slope < 0)) {
      throw const FormatException('Invalid maximum slope.');
    }
    if (width != null && (!width.isFinite || width <= 0)) {
      throw const FormatException('Invalid minimum width.');
    }
    return {
      if (avoidStairs) 'avoid_stairs': true,
      if (avoidSteepSlopes) 'avoid_steep_slopes': true,
      if (avoidRoughSurfaces) 'avoid_rough_surfaces': true,
      'max_slope': ?slope,
      'min_width': ?width,
    };
  }

  String get summary => [
    if (avoidStairs) 'Avoid stairs',
    if (avoidSteepSlopes) 'Avoid steep slopes',
    if (avoidRoughSurfaces) 'Avoid rough surfaces',
    if (maxSlope != null) 'Max slope $maxSlope%',
    if (minWidth != null) 'Min width $minWidth m',
  ].join(' · ');
}
