import 'package:material_ui/material_ui.dart';
import '../fiu_pilot/route_preferences.dart';

class PreferenceDialog extends StatefulWidget {
  final RoutePreferences initial;
  const PreferenceDialog({super.key, required this.initial});

  @override
  State<PreferenceDialog> createState() => _PreferenceDialogState();
}

class _PreferenceDialogState extends State<PreferenceDialog> {
  final form = GlobalKey<FormState>();
  late bool stairs = widget.initial.avoidStairs;
  late bool steep = widget.initial.avoidSteepSlopes;
  late bool rough = widget.initial.avoidRoughSurfaces;
  late final slope = TextEditingController(
    text: widget.initial.maxSlope?.toString() ?? '',
  );
  late final width = TextEditingController(
    text: widget.initial.minWidth?.toString() ?? '',
  );

  @override
  void dispose() {
    slope.dispose();
    width.dispose();
    super.dispose();
  }

  void apply() {
    if (form.currentState?.validate() != true) {
      return;
    }
    Navigator.of(context).pop(
      RoutePreferences(
        avoidStairs: stairs,
        avoidSteepSlopes: steep,
        avoidRoughSurfaces: rough,
        maxSlope: RoutePreferences.parseLimit(slope.text, slope: true),
        minWidth: RoutePreferences.parseLimit(width.text, slope: false),
      ),
    );
  }

  void reset() {
    form.currentState?.reset();
    setState(() {
      stairs = steep = rough = false;
      slope.clear();
      width.clear();
    });
  }

  Widget toggle(
    String id,
    String label,
    bool active,
    ValueChanged<bool> change,
  ) => SwitchListTile(
    key: ValueKey(id),
    value: active,
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    onChanged: (v) => setState(() => change(v)),
  );

  Widget limit(bool isSlope) => TextFormField(
    key: ValueKey(isSlope ? 'maxSlope' : 'minWidth'),
    controller: isSlope ? slope : width,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    textInputAction: isSlope ? TextInputAction.next : TextInputAction.done,
    decoration: InputDecoration(
      labelText: isSlope ? 'Maximum slope' : 'Minimum path width',
      suffixText: isSlope ? '%' : 'm',
      hintText: 'Optional',
      errorMaxLines: 3,
      border: const OutlineInputBorder(),
    ),
    validator: (raw) {
      try {
        RoutePreferences.parseLimit(raw ?? '', slope: isSlope);
        return null;
      } on FormatException catch (e) {
        return e.message;
      }
    },
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    backgroundColor: Colors.white,
    scrollable: true,
    title: const Text('Route preferences'),
    content: SizedBox(
      width: 420,
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'These settings apply to campus searches in this session. They do not change your saved profile.',
            ),
            const SizedBox(height: 8),
            toggle('avoidStairs', 'Avoid stairs', stairs, (v) => stairs = v),
            toggle(
              'avoidSteepSlopes',
              'Avoid steep slopes',
              steep,
              (v) => steep = v,
            ),
            toggle(
              'avoidRoughSurfaces',
              'Avoid rough surfaces',
              rough,
              (v) => rough = v,
            ),
            const SizedBox(height: 14),
            limit(true),
            const SizedBox(height: 16),
            limit(false),
            const SizedBox(height: 12),
            const Text(
              'Blank fields use profile defaults. Some paths have no recorded slope or width.',
              style: TextStyle(color: Color(0xFF425F64)),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('resetPreferences'),
                onPressed: reset,
                icon: const Icon(Icons.restart_alt),
                label: const Text('Reset preferences'),
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        key: const ValueKey('cancelPreferences'),
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('applyPreferences'),
        onPressed: apply,
        child: const Text('Apply'),
      ),
    ],
  );
}
