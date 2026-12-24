import 'package:material_ui/material_ui.dart';

import 'mobility_samples.dart';
import 'survey_data.dart' as data;

/// Compare the saved default filters locally. Never update the account.
class MobilityCheck extends StatefulWidget {
  const MobilityCheck({
    super.key,
    required this.girne,
    this.initialIndex = 0,
    this.showOther = true,
    this.onProfile,
  });
  final bool girne;
  final bool showOther;
  final int initialIndex;
  final ValueChanged<int>? onProfile;

  @override
  State<MobilityCheck> createState() => _MobilityCheckState();
}

class _MobilityCheckState extends State<MobilityCheck> {
  late int selected;

  @override
  void initState() {
    super.initState();
    selected = widget.initialIndex;
  }

  Widget result(String title, String detail) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(detail),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final sample = mobilitySamples[selected];
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Compare profiles')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.girne ? 'Girne' : 'FIU campus pilot',
                    style: text.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Default rules only. Changes stay in this preview.',
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (var i = 0; i < mobilitySamples.length; i++)
                        ChoiceChip(
                          label: Text(mobilitySamples[i].label),
                          selected: selected == i,
                          onSelected: (_) {
                            setState(() => selected = i);
                            widget.onProfile?.call(i);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Semantics(liveRegion: true, child: Text(sample.rules)),
                  const SizedBox(height: 14),
                  Container(
                    key: const ValueKey('preview-map-assessment'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xfffff4d9),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: DefaultTextStyle.merge(
                      style: const TextStyle(color: Color(0xff382c13)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Unverified map data. Do not use for navigation.',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          if (widget.girne) ...[
                            result(
                              'Steps · ${data.stairsLength} m',
                              sample.stairs,
                            ),
                            if (widget.showOther) ...[
                              result(
                                'Other path · ${data.detourLength} m',
                                sample.other,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Four mapped footpaths. Kerbs and travel direction still need checking.',
                              ),
                            ] else
                              const Text(
                                'The other path is hidden in Path preview.',
                              ),
                          ] else ...[
                            result(
                              '${data.pilotLines.length} campus service roads',
                              sample.campus,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Pedestrian access is unconfirmed. Nearby roads and individual entrances are outside this check.',
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text('© OpenStreetMap contributors · ODbL'),
                  const Divider(height: 26),
                  ExpansionTile(
                    key: const ValueKey('routing-demo'),
                    tilePadding: EdgeInsets.zero,
                    title: const Text('How routing works'),
                    subtitle: const Text('Optional demo with invented paths'),
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xff103440),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: DefaultTextStyle(
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            height: 1.4,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Synthetic example',
                                style: TextStyle(
                                  color: Color(0xff97e3d2),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'These distances come from four invented paths with the same endpoints. They do not describe FIU or Girne.',
                              ),
                              const SizedBox(height: 10),
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  '${sample.label} · ${sample.example}',
                                  style: const TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(sample.reason),
                            ],
                          ),
                        ),
                      ),
                    ],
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
