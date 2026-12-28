import 'package:material_ui/material_ui.dart';
import '../fiu_pilot/api.dart';

Future<bool> confirmEstimate(
  BuildContext context,
  String profile, {
  bool afterMissingData = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final label = profiles[profile] ?? profile;
        final stack =
            MediaQuery.sizeOf(ctx).width < 480 ||
            MediaQuery.textScalerOf(ctx).scale(14) > 17;
        final cancel = TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(88, 48)),
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        );
        final accept = FilledButton(
          key: const ValueKey('confirmEstimate'),
          style: FilledButton.styleFrom(minimumSize: const Size(88, 48)),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(
            afterMissingData ? 'Show estimated routes' : 'Show estimates',
            textAlign: TextAlign.center,
          ),
        );
        return Dialog(
          backgroundColor: Colors.white,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
          constraints: const BoxConstraints(maxWidth: 504),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: SingleChildScrollView(
            key: const ValueKey('estimateConsentBody'),
            padding: EdgeInsets.all(stack ? 18 : 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.terrain_outlined, color: _estimateTeal),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        label,
                        style: const TextStyle(
                          color: _estimateTeal,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Semantics(
                  header: true,
                  namesRoute: true,
                  child: Text(
                    afterMissingData
                        ? 'Accessibility data is incomplete'
                        : 'Compare estimated routes?',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: _estimateInk,
                      height: 1.2,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (afterMissingData) ...[
                  const Text(
                    'We could not confirm a route with your settings. Would you like to compare estimates?',
                  ),
                  const SizedBox(height: 10),
                ],
                const Text(
                  'Path width and wheelchair access may be unknown. The model can miss kerbs, ramps and steep sections. We check approved closures when you request an estimate.',
                ),
                const SizedBox(height: 16),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xfffff4da),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'For planning only. Do not use for navigation. No GPS guidance.',
                      style: TextStyle(
                        color: Color(0xff674300),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                if (stack) ...[
                  accept,
                  const SizedBox(height: 4),
                  cancel,
                ] else
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 4,
                    children: [cancel, accept],
                  ),
              ],
            ),
          ),
        );
      },
    ) ??
    false;

const _estimateInk = Color(0xff102e38);
const _estimateTeal = Color(0xff006d5f);

String? _comparePaths(List<RouteEstimate> paths) {
  final best = paths.first;
  final shortest = paths.where((p) => p.kind == 'shortest').firstOrNull;
  if (shortest == null) return null;
  final distance = best.path.metres - shortest.path.metres;
  final savings = shortest.score - best.score;
  if (distance < 0.01 || savings < 0.01) return null;
  return 'The lowest-score path is ${distance.toStringAsFixed(2)} m longer '
      'than the shortest path. Its score is ${savings.toStringAsFixed(2)} points lower for this profile.';
}

class EstimatePanel extends StatelessWidget {
  const EstimatePanel({
    super.key,
    required this.options,
    required this.current,
    required this.onChoose,
  });
  final List<RouteEstimate> options;
  final Journey current;
  final ValueChanged<RouteEstimate> onChoose;

  @override
  Widget build(BuildContext context) {
    final chosen = options.firstWhere((v) => identical(v.path, current));
    final text = Theme.of(context).textTheme;
    const ink = _estimateInk;
    const teal = _estimateTeal;
    final comparison = _comparePaths(options);
    String fmt(double v) => v.toStringAsFixed(2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Compare estimates', style: text.titleLarge),
        const SizedBox(height: 6),
        Text(
          options.length == 1
              ? 'One path matches the available data and filters.'
              : comparison ??
                    'The lowest score comes first. Select a path to see it on the map.',
        ),
        const SizedBox(height: 10),
        for (final v in options)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
                side: BorderSide(
                  color: chosen == v ? teal : const Color(0xffc2cecc),
                  width: chosen == v ? 2 : 1,
                ),
              ),
              color: chosen == v ? const Color(0xffe5f5f1) : Colors.white,
              child: Semantics(
                selected: chosen == v,
                button: true,
                child: InkWell(
                  key: ValueKey('estimate-${v.kind}'),
                  onTap: () => onChoose(v),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              chosen == v
                                  ? Icons.check_circle
                                  : Icons.radio_button_unchecked,
                              color: teal,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${v.title} · ${fmt(v.path.metres)} m',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Score ${fmt(v.score)}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text('Highest section average ${fmt(v.peak)}%'),
                        if (v.reportCost > 0)
                          const Text('Approved report affects this path.'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 6),
        Text('How this path scored', style: text.titleMedium),
        const SizedBox(height: 6),
        for (final (label, value) in [
          ('Distance points', chosen.path.metres),
          ('Section slopes', chosen.gradeCost),
          ('Rough or unknown surface', chosen.surfaceCost),
          ('Approved reports', chosen.reportCost),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Expanded(child: Text(label)),
                const SizedBox(width: 8),
                Text(
                  fmt(value),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        const Divider(),
        const Text(
          'Scores compare paths within this profile. Slopes are assessed section by section in both directions. Local gradients may be steeper.',
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xfffff4da),
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.all(12),
          child: Text(
            'Unverified access · ${current.points.length - 1} sections\n'
            'Unknown width: ${chosen.missingWidths}\n'
            'Unknown wheelchair access: ${chosen.missingAccess}\n'
            'Under 30 m, low confidence: ${chosen.short}\n'
            'Kerbs and ramps require a site check.',
            style: const TextStyle(color: Color(0xff674300)),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'FIU terrain model · archiMap, 28 Dec 2026. Report status at request time only.',
        ),
      ],
    );
  }
}
