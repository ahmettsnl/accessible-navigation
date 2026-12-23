import 'package:material_ui/material_ui.dart';

import 'mobility_samples.dart';
import 'survey_data.dart' as data;

/// Local, read-only comparison of default rules. No account or route changes.
class MobilityCheck extends StatefulWidget {
  const MobilityCheck({super.key, required this.girne});
  final bool girne;

  @override
  State<MobilityCheck> createState() => _MobilityCheckState();
}

class _MobilityCheckState extends State<MobilityCheck> {
  int selected = 0;

  Widget result(String title, String detail) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 3),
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
                  Text('Choose a profile', style: text.titleLarge),
                  const Text(
                    'Default settings only. Your account stays unchanged.',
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
                          onSelected: (_) => setState(() => selected = i),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Semantics(liveRegion: true, child: Text(sample.rules)),
                  const Divider(height: 28),
                  Text(
                    widget.girne ? 'Girne' : 'FIU campus pilot',
                    style: text.titleLarge,
                  ),
                  const Text(
                    'Unverified map data. Do not use for navigation.',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  if (widget.girne) ...[
                    result('Steps · ${data.stairsLength} m', sample.stairs),
                    result('Other path · ${data.detourLength} m', sample.other),
                    const SizedBox(height: 8),
                    const Text(
                      'Four mapped footpaths. Kerbs and travel direction still need checking.',
                    ),
                  ] else ...[
                    result('8 campus service roads', sample.campus),
                    const SizedBox(height: 8),
                    const Text(
                      'Pedestrian access is unconfirmed. The university listing does not describe each entrance.',
                    ),
                  ],
                  const SizedBox(height: 8),
                  const Text('© OpenStreetMap contributors · ODbL'),
                  const SizedBox(height: 16),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xff103440),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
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
                            const SizedBox(height: 4),
                            const Text(
                              'Same start and destination, four invented paths.',
                            ),
                            const SizedBox(height: 10),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                '${sample.label} · ${sample.example}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 20,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(sample.reason),
                            const SizedBox(height: 10),
                            const Text(
                              'Saved result from the routing algorithm. These distances do not belong to the map above.',
                            ),
                          ],
                        ),
                      ),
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
