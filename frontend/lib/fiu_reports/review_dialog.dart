import 'package:material_ui/material_ui.dart';

import '../fiu_pilot/api.dart' show profiles;
import 'report_api.dart' show Report;
import 'report_impact.dart';

typedef ReviewDecision = ({String note, ReportImpact? impact});

String reviewVerb(String status) => switch (status) {
  'approved' => 'Approve',
  'rejected' => 'Reject',
  'resolved' => 'Resolve',
  _ => status,
};

Future<ReviewDecision?> askReview(
  BuildContext context,
  Report report,
  String status, {
  bool demo = false,
}) {
  final approve = status == 'approved';
  final partial = partialTypes.contains(report.type);
  final obstacle = obstacleTypes.contains(report.type);
  var note = '';
  var mode = ImpactMode.full;
  var cost = 2.0;
  final selected = <String>{};
  final verb = reviewVerb(status);
  return showDialog<ReviewDecision>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) {
        final impact = approve && obstacle
            ? (mode == ImpactMode.full
                  ? const ReportImpact.full()
                  : ReportImpact(
                      mode,
                      selected,
                      multiplier: mode == ImpactMode.penalty ? cost : null,
                    ))
            : null;
        final ready =
            (demo || note.trim().length >= 5) &&
            (impact == null || impact.allowed(report.type));
        return AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 24,
          ),
          title: Text(
            demo ? 'Demo · $verb sample?' : '$verb report #${report.id}?',
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (demo)
                  const Text(
                    'Practice only. Nothing is published or sent.',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  )
                else
                  Text(
                    approve
                        ? 'Only approve after checking the report and segment. Approval is public and can change routes.'
                        : status == 'resolved'
                        ? 'Confirm the obstacle has been removed. Its effect on routes will end.'
                        : 'Reject an inaccurate or unverified report. It will remain private.',
                  ),
                if (approve && obstacle) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Routing effect',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                  ),
                  if (partial) ...[
                    for (final option in ImpactMode.values)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: ChoiceChip(
                          key: ValueKey('impact-${option.code}'),
                          label: Text(option.label),
                          selected: mode == option,
                          onSelected: (_) => update(() {
                            mode = option;
                          }),
                        ),
                      ),
                  ] else
                    const Text(
                      'This obstacle blocks the segment for all profiles.',
                    ),
                  if (mode != ImpactMode.full) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Choose all affected profiles',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final entry in profiles.entries)
                          FilterChip(
                            key: ValueKey('affected-${entry.key}'),
                            label: Text(entry.value),
                            selected: selected.contains(entry.key),
                            onSelected: (chosen) => update(() {
                              if (chosen) {
                                selected.add(entry.key);
                              } else {
                                selected.remove(entry.key);
                              }
                            }),
                          ),
                      ],
                    ),
                    if (mode == ImpactMode.penalty) ...[
                      const Text(
                        'The segment stays available. A higher cost can favor another path.',
                      ),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final v in [1.5, 2.0, 3.0])
                            ChoiceChip(
                              label: Text('×$v'),
                              selected: v == cost,
                              onSelected: (_) => update(() {
                                cost = v;
                              }),
                            ),
                        ],
                      ),
                    ],
                  ],
                  const SizedBox(height: 10),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      impact?.valid == true
                          ? impact!.summary
                          : 'Select at least one profile.',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (!demo)
                    const Text(
                      'Default expiry is 72 hours. Resolve sooner if cleared.',
                    ),
                ],
                if (!demo) ...[
                  const SizedBox(height: 14),
                  TextField(
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 500,
                    onChanged: (v) => update(() {
                      note = v;
                    }),
                    decoration: const InputDecoration(
                      labelText: 'Review note',
                      hintText: 'Give a reason (5–500 characters)',
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const ValueKey('confirmReview'),
              onPressed: ready
                  ? () => Navigator.pop<ReviewDecision>(ctx, (
                      note: note.trim(),
                      impact: partial ? impact : null,
                    ))
                  : null,
              child: Text(demo ? 'Demo $verb' : verb),
            ),
          ],
        );
      },
    ),
  );
}
