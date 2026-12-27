import 'package:flutter/services.dart' as services;
import 'package:material_ui/material_ui.dart';

import '../fiu_pilot/api.dart' show profiles;
import 'data.dart';
import 'viewer.dart';

// The floor plan identifies halls, not surveyed exterior doors.
// Never use these image coordinates for outdoor snapping or routing.
final _halls = [
  for (final name in const ['Lower entrance hall', 'Right entrance hall'])
    places.singleWhere((p) => p.floor == Level.ground && p.name == name),
];

bool isFiuHall(Place? place) => _halls.contains(place);

Future<void> showFiuAccess(
  BuildContext context, {
  String profile = 'standard',
  Place? from,
  Place? to,
}) async {
  final hall = isFiuHall(to)
      ? to!
      : isFiuHall(from)
      ? from!
      : _halls.first;
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => _EntranceAccess(profile: profile, initial: hall),
    ),
  );
}

String entranceChecklist(Place hall) {
  if (!isFiuHall(hall)) {
    throw ArgumentError('Select a ground-floor entrance hall.');
  }
  return [
    'FIU · ${hall.title}',
    'Field notes only. Unverified until reviewed.',
    'Date and time ______',
    'Exterior door or landmark ______',
    'Step-free approach (yes / no / unknown) ______',
    'Steps and kerbs, count and height (cm) ______',
    'Ramp present and measured slope (%) ______',
    'Narrowest clear opening with door open (cm) ______',
    'Threshold height (cm) ______',
    'Turning space and door operation ______',
    'Handrails and resting space ______',
    'Surface and temporary barriers ______',
    'Lift location, operation and floors served ______',
    'Other observations ______',
    'Leave unmeasured fields blank. Never assume zero.',
  ].join('\n');
}

class _EntranceAccess extends StatefulWidget {
  const _EntranceAccess({required this.profile, required this.initial});
  final String profile;
  final Place initial;

  @override
  State<_EntranceAccess> createState() => _EntranceAccessState();
}

class _EntranceAccessState extends State<_EntranceAccess> {
  late Place hall = widget.initial;
  bool showPlan = false;
  String? copyMessage;

  static const _ink = Color(0xff103440);
  static const _teal = Color(0xff006b61);

  Future<void> copyNotes() async {
    final selected = hall;
    final text = entranceChecklist(selected);
    try {
      await services.Clipboard.setData(services.ClipboardData(text: text));
    } catch (_) {
      if (!mounted || hall != selected) {
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Select and copy the checklist'),
          content: SingleChildScrollView(child: SelectableText(text)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done'),
            ),
          ],
        ),
      );
      return;
    }
    if (mounted && hall == selected) {
      setState(
        () =>
            copyMessage = 'Copied for ${selected.name}. Paste into your notes.',
      );
    }
  }

  Widget status(String label) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 3,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        const Text('Not verified', style: TextStyle(color: Color(0xff784400))),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final styles = Theme.of(context).textTheme;
    final profile = profiles[widget.profile] ?? 'Standard';
    final hint = switch (widget.profile) {
      'wheelchair' =>
        'Check for a step-free approach, clear door width and space to turn. Ask whether the lift serves your floor.',
      'crutches' =>
        'Check for steps, handrails, slippery surfaces and a door that can be opened without losing support.',
      'limited_mobility' =>
        'Check the walking distance, slope, places to rest and whether a working lift serves your floor.',
      _ =>
        'Check which doors are open and whether the approach has steps or temporary barriers.',
    };
    final id = _halls.indexOf(hall) + 1;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: _ink,
        foregroundColor: Colors.white,
        title: const Text('FIU building access'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            child: const Text('Close'),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Ground floor', style: styles.titleLarge),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (var i = 0; i < _halls.length; i++)
                        ChoiceChip(
                          key: ValueKey('entrance-hall-$i'),
                          label: Text(i == 0 ? 'Lower hall' : 'Right hall'),
                          selected: hall == _halls[i],
                          onSelected: (_) => setState(() {
                            hall = _halls[i];
                            copyMessage = null;
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: _ink,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              hall.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '$profile · Entry unverified',
                              style: const TextStyle(
                                color: Color(0xffffdf95),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              hint,
                              style: const TextStyle(
                                color: Colors.white,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const ValueKey('entrance-plan'),
                    icon: const Icon(Icons.map_outlined),
                    label: Text(
                      showPlan ? 'Hide floor plan' : 'Show on floor plan',
                    ),
                    onPressed: () => setState(() => showPlan = !showPlan),
                  ),
                  if (showPlan) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 268,
                      child: FloorViewer(
                        key: ValueKey('hall-plan-$id'),
                        floor: hall.floor,
                        line: [hall.at],
                        first: '$id',
                        last: '',
                        description: hall.title,
                      ),
                    ),
                    Text(
                      'Marker $id · ${hall.name}. Approximate hall location only.',
                    ),
                    const SizedBox(height: 6),
                    const Text('Source · FIU ground floor plan'),
                  ],
                  const SizedBox(height: 14),
                  Text('Access checks', style: styles.titleMedium),
                  status('Step-free approach'),
                  status('Door width and threshold'),
                  status('Lift access'),
                  const Divider(height: 24),
                  const Text(
                    'OpenStreetMap reports limited wheelchair access for FIU as a whole. It does not identify which doors are accessible.',
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Confirm access with FIU before travelling.',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '© OpenStreetMap contributors · ODbL · Way 1266800351',
                    style: TextStyle(fontSize: 12, color: Color(0xff425f64)),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _teal,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.content_copy),
                    label: const Text('Copy field checklist'),
                    onPressed: copyNotes,
                  ),
                  const SizedBox(height: 6),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      copyMessage ??
                          'Copy a blank form for this hall to fill in on site. No data is submitted.',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
