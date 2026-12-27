import 'package:material_ui/material_ui.dart';

const disabilityOptions = <String>[
  '',
  'Wheelchair user',
  'Crutches user',
  'Limited mobility',
  'Visual impairment',
  'Hearing impairment',
  'Other',
];

class DisabilityChoice extends StatefulWidget {
  const DisabilityChoice({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final String value;
  final ValueChanged<String>? onChanged;
  @override
  State<DisabilityChoice> createState() => _DisabilityChoiceState();
}

class _DisabilityChoiceState extends State<DisabilityChoice> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final current = widget.value;
    final enabled = widget.onChanged != null;
    final choices = [...disabilityOptions];
    final match = choices.indexWhere(
      (s) => s.toLowerCase() == current.toLowerCase(),
    );
    if (match < 0) {
      choices.add(current);
    }
    final selected = match < 0 ? current : choices[match];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          child: InkWell(
            key: const ValueKey('nav-disability_type'),
            onTap: enabled
                ? () {
                    FocusScope.of(context).unfocus();
                    setState(() => _open = !_open);
                  }
                : null,
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: 'Disability type (optional)',
                enabled: enabled,
                border: const OutlineInputBorder(),
                suffixIcon: Icon(_open ? Icons.expand_less : Icons.expand_more),
              ),
              child: Text(selected.isEmpty ? 'Leave blank' : selected),
            ),
          ),
        ),
        if (_open)
          Material(
            color: const Color(0xfff0f7f6),
            borderRadius: BorderRadius.circular(14),
            child: Column(
              children: [
                for (final value in choices)
                  ListTile(
                    key: ValueKey('disability-choice-$value'),
                    title: Text(value.isEmpty ? 'Leave blank' : value),
                    selected: selected == value,
                    trailing: selected == value
                        ? const Icon(Icons.check)
                        : null,
                    onTap: !enabled
                        ? null
                        : () {
                            setState(() => _open = false);
                            widget.onChanged!(value);
                          },
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
