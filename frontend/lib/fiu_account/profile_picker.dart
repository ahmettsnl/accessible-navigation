import 'package:material_ui/material_ui.dart';

import '../fiu_pilot/api.dart' show profiles;
import 'auth_api.dart';

typedef RouteChoice = ({String profile, int? destination});

Future<RouteChoice?> showProfilePicker({
  required BuildContext context,
  required String name,
  required String? preferred,
  required Map<int, String> places,
  required Future<int?> Function() readFavourite,
  required VoidCallback onExpired,
}) => showModalBottomSheet<RouteChoice>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Colors.white,
  builder: (_) => _ProfilePicker(
    name: name,
    preferred: preferred,
    places: places,
    readFavourite: readFavourite,
    onExpired: onExpired,
  ),
);

class _ProfilePicker extends StatefulWidget {
  const _ProfilePicker({
    required this.name,
    required this.preferred,
    required this.places,
    required this.readFavourite,
    required this.onExpired,
  });
  final String name;
  final String? preferred;
  final Map<int, String> places;
  final Future<int?> Function() readFavourite;
  final VoidCallback onExpired;
  @override
  State<_ProfilePicker> createState() => _ProfilePickerState();
}

class _ProfilePickerState extends State<_ProfilePicker> {
  bool _waiting = true;
  bool _include = false;
  int? _id;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!_waiting) {
      setState(() {
        _error = null;
        _waiting = true;
      });
    }
    try {
      final value = await widget.readFavourite();
      if (!mounted) {
        return;
      }
      setState(() {
        _waiting = false;
        _id = widget.places.containsKey(value) ? value : null;
        _include = _id != null;
        if (value != null && _id == null) {
          _error =
              'Favourite unavailable in this area. Your destination will stay the same.';
        }
      });
    } on AuthFailure catch (e) {
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      if (e.expired) {
        Navigator.pop(context);
        widget.onExpired();
        return;
      }
      setState(() {
        _waiting = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final preferred = widget.preferred;
    final codes = [
      if (preferred != null && profiles.containsKey(preferred)) preferred,
      for (final key in profiles.keys)
        if (key != preferred) key,
    ];
    const icons = {
      'standard': Icons.directions_walk,
      'wheelchair': Icons.accessible,
      'crutches': Icons.person_outline,
      'limited_mobility': Icons.directions_walk_outlined,
    };
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Choose a profile',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const Text('Tap a profile to apply it to this route only.'),
              const SizedBox(height: 12),
              if (_waiting)
                const LinearProgressIndicator(
                  semanticsLabel: 'Loading favourite',
                )
              else ...[
                if (_id != null)
                  Material(
                    color: const Color(0xffe5f5f1),
                    borderRadius: BorderRadius.circular(16),
                    child: CheckboxListTile(
                      key: const ValueKey('include-favourite'),
                      value: _include,
                      title: Text(widget.places[_id]!),
                      subtitle: Text(
                        _include
                            ? 'Use as destination'
                            : 'Keep current destination',
                      ),
                      onChanged: (v) => setState(() => _include = v == true),
                    ),
                  )
                else if (_error != null)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(liveRegion: true, child: Text(_error!)),
                      TextButton(
                        onPressed: _load,
                        child: const Text('Try again'),
                      ),
                    ],
                  )
                else
                  const Text(
                    'No favourite saved. Your destination will stay the same.',
                  ),
                const SizedBox(height: 8),
                for (final code in codes)
                  ListTile(
                    key: ValueKey('quick-$code'),
                    leading: Icon(
                      icons[code] ?? Icons.person_outline,
                      color: const Color(0xff006d5f),
                    ),
                    title: Text(
                      profiles[code]!,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: code == preferred
                        ? Text('${widget.name} · Saved profile')
                        : null,
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.pop<RouteChoice>(context, (
                      profile: code,
                      destination: _include ? _id : null,
                    )),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
