import 'package:material_ui/material_ui.dart';
import '../fiu_pilot/api.dart';

Future<bool> confirmEstimate(
  BuildContext context,
  String profile, {
  bool afterMissingData = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(
          afterMissingData
              ? 'Accessibility data is incomplete'
              : 'Compare estimated routes?',
        ),
        content: afterMissingData
            ? Text(
                'We could not confirm a route for ${profiles[profile]} with your settings. '
                'Would you like to compare estimated routes?\n\n'
                'The model may miss kerbs, ramps or steep sections. Path width and wheelchair access may be unknown. '
                'We check approved closures again when you request an estimate.\n\n'
                'For planning only. Do not use for navigation. No GPS guidance.',
              )
            : Text(
                '${profiles[profile]} · For planning only.\n\n'
                'This comparison can include paths with unknown clear width or wheelchair access. '
                'The terrain model may miss kerbs, ramps and short steep sections. '
                'Approved closures are checked when you request it.\n\n'
                'Do not use this estimate for navigation. GPS tracking is unavailable.',
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('confirmEstimate'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              afterMissingData ? 'Show estimated routes' : 'Show estimates',
            ),
          ),
        ],
      ),
    ) ??
    false;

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
    const ink = Color(0xff102e38);
    const teal = Color(0xff006d5f);
    String fmt(double v) => v.toStringAsFixed(2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Compare estimates', style: text.titleLarge),
        const SizedBox(height: 6),
        Text(
          options.length == 1
              ? 'One path matches the available data and filters.'
              : 'The lowest score comes first. Select a path to see it on the map.',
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
                          'Score ${fmt(v.score)} · Highest section average ${fmt(v.peak)}%',
                        ),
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
