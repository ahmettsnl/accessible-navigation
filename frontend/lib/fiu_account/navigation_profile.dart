import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../adaptive_panels.dart';
import '../fiu_pilot/api.dart' show profiles;
import 'auth_api.dart';
import 'address_map.dart';
import 'disability_choice.dart';
import 'package:latlong2/latlong.dart' show LatLng;

const _teal = Color(0xff006d5f);
const _ink = Color(0xff102e38);
const _fields = <String, (String, int)>{
  'phone': ('Phone number', 28),
  'address': ('Address', 200),
  'disability_type': ('Disability type', 80),
  'emergency_name': ('Emergency contact name', 100),
  'emergency_phone': ('Emergency contact phone', 28),
};

String? navigationFieldError(String key, String? input) {
  final value = input?.trim() ?? '';
  if (key == 'disability_type' && value.isEmpty) {
    return null;
  }
  final field = _fields[key]!;
  if (value.length < 2 || value.length > field.$2) {
    return 'Enter 2 to ${field.$2} characters.';
  }
  if (key.endsWith('phone') &&
      !RegExp(
        r'^[+]?[0-9]{7,15}$',
      ).hasMatch(value.replaceAll(RegExp(r'[ ()-]'), ''))) {
    return 'Use 7 to 15 digits, with an optional +.';
  }
  return null;
}

class NavigationStore {
  const NavigationStore(this.api, this.session);
  final AuthApi api;
  final Session session;

  Future<int?> favourite(int area) async {
    if (session.token.trim().isEmpty) {
      throw const AuthFailure('Sign in again.', expired: true);
    }
    final url = Uri.parse(
      "${api.base.replaceFirst(RegExp(r'/+$'), '')}/auth/me/navigation?summary=true",
    );
    try {
      final r = await api.client
          .get(url, headers: {'Authorization': 'Bearer ${session.token}'})
          .timeout(const Duration(seconds: 12));
      if (r.statusCode == 401 || r.statusCode == 403) {
        throw const AuthFailure('Sign in again.', expired: true);
      }
      if (r.statusCode != 200) {
        throw const FormatException();
      }
      final raw = jsonDecode(utf8.decode(r.bodyBytes));
      if (raw is! Map || !raw.containsKey('profile')) {
        throw const FormatException();
      }
      final data = raw['profile'];
      if (data == null) {
        return null;
      }
      if (data is! Map || !data.containsKey('favorite_node_id')) {
        throw const FormatException();
      }
      final id = data['favorite_node_id'];
      if (id == null) {
        return null;
      }
      if (id is! int || id <= 0 || data['favorite_area_id'] is! int) {
        throw const FormatException();
      }
      if (data['favorite_area_id'] != area) {
        throw const AuthFailure('Your favourite belongs to another area.');
      }
      return id;
    } on AuthFailure {
      rethrow;
    } catch (_) {
      throw const AuthFailure(
        'Could not load the favourite. You can still choose a profile.',
      );
    }
  }

  Future<Map<String, dynamic>?> request([Map<String, dynamic>? changes]) async {
    if (session.token.trim().isEmpty) {
      throw const AuthFailure('Sign in again.', expired: true);
    }
    final url = Uri.parse(
      "${api.base.replaceFirst(RegExp(r'/+$'), '')}/auth/me/navigation",
    );
    final headers = {
      'Authorization': 'Bearer ${session.token}',
      if (changes != null) 'Content-Type': 'application/json; charset=utf-8',
    };
    try {
      final response =
          await (changes == null
                  ? api.client.get(url, headers: headers)
                  : api.client.patch(
                      url,
                      headers: headers,
                      body: utf8.encode(jsonEncode(changes)),
                    ))
              .timeout(const Duration(seconds: 25));
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const AuthFailure('Sign in again.', expired: true);
      }
      if (response.statusCode == 404 || response.statusCode == 405) {
        throw const AuthFailure(
          'Navigation profiles are unavailable on this server. You can still plan a general route.',
        );
      }
      if (response.statusCode == 422) {
        throw const AuthFailure(
          'Check the details and choose an active campus point.',
        );
      }
      if (response.statusCode != 200) {
        throw const AuthFailure(
          'Could not confirm profile details. Please try again.',
        );
      }
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is! Map || !body.containsKey('profile')) {
        throw const FormatException();
      }
      final item = body['profile'];
      if (item == null && (changes == null || changes['clear'] == true)) {
        return null;
      }
      if (item is! Map<String, dynamic> ||
          _fields.keys.any((k) => item[k] is! String) ||
          (item['favorite_node_id'] != null &&
              (item['favorite_node_id'] is! int ||
                  item['favorite_area_id'] is! int))) {
        throw const FormatException();
      }
      if (changes != null && changes.keys.any((k) => item[k] != changes[k])) {
        throw const AuthFailure(
          'Could not confirm the change. Reopen this page to check.',
        );
      }
      return item;
    } on AuthFailure {
      rethrow;
    } on FormatException {
      throw const AuthFailure(
        'Unexpected profile response. Reopen this page to check.',
      );
    } catch (_) {
      throw const AuthFailure(
        'Connection interrupted. Reopen this page to check your details.',
      );
    }
  }
}

class NavigationProfilePage extends StatefulWidget {
  const NavigationProfilePage({
    super.key,
    required this.store,
    required this.area,
    required this.places,
    required this.onExpired,
  });
  final NavigationStore store;
  final int area;
  final Future<Map<int, String>> Function() places;
  final VoidCallback onExpired;
  @override
  State<NavigationProfilePage> createState() => _NavigationProfilePageState();
}

class _NavigationProfilePageState extends State<NavigationProfilePage> {
  final _form = GlobalKey<FormState>();
  final _inputs = {for (final k in _fields.keys) k: TextEditingController()};
  Map<int, String> _names = {};
  bool _busy = true, _loaded = false, _saved = false, _dirty = false;
  int? _favorite, _area;
  String? _error;
  String? _profileNotice;
  LatLng? _pin;

  void _changePin(LatLng? pin) {
    setState(() {
      _pin = pin;
      _dirty = true;
      _error = null;
    });
  }

  Future<void> _pickAddress() async {
    FocusScope.of(context).unfocus();
    final choice = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute<LatLng>(builder: (_) => AddressMapPage(initial: _pin)),
    );
    if (mounted && choice != null) {
      _changePin(choice);
    }
  }

  bool get _available =>
      _favorite == null ||
      (_area == widget.area && _names.containsKey(_favorite));

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    for (final field in _inputs.values) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _run([Map<String, dynamic>? changes]) async {
    if (changes != null || !_busy) {
      setState(() {
        _busy = true;
        _error = null;
      });
    }
    try {
      final value = await widget.store.request(changes);
      if (!mounted) {
        return;
      }
      if (changes == null) {
        try {
          _names = await widget.places();
        } catch (_) {
          _names = {};
        }
      }
      if (!mounted) {
        return;
      }
      if (changes?['clear'] == true) {
        _form.currentState?.reset();
      }
      for (final k in _inputs.keys) {
        final raw = value?[k] as String? ?? '';
        if (k == 'address') {
          final parsed = ProfileAddress.parse(raw);
          _inputs[k]!.text = parsed.label;
          _pin = parsed.point;
        } else {
          _inputs[k]!.text = raw;
        }
      }
      setState(() {
        _favorite = value?['favorite_node_id'] as int?;
        _area = _favorite == null ? null : value?['favorite_area_id'] as int?;
        _saved = value != null;
        _loaded = true;
        _dirty = false;
        _profileNotice = changes == null
            ? null
            : value == null
            ? 'Navigation details removed.'
            : 'Navigation profile saved.';
      });
    } on AuthFailure catch (e) {
      if (!mounted) {
        return;
      }
      if (e.expired) {
        Navigator.of(context).pop();
        widget.onExpired();
        return;
      }
      setState(() => _error = e.message);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _clear() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove navigation details?'),
        content: const Text(
          'This removes your saved place, address, phone, disability type and emergency contact. Your account stays active.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (mounted && confirm == true) {
      await _run({'clear': true});
    }
  }

  void _save() {
    FocusScope.of(context).unfocus();
    if (_form.currentState!.validate()) {
      _run({
        for (final k in _inputs.keys)
          k: k == 'address'
              ? ProfileAddress(_inputs[k]!.text, _pin).encode()
              : _inputs[k]!.text.trim(),
        'favorite_node_id': _favorite,
        'favorite_area_id': _area,
      });
    }
  }

  void _markChanged() {
    if (!_dirty || _error != null) {
      setState(() {
        _dirty = true;
        _error = null;
      });
    }
  }

  List<Widget> _fieldsFor({required bool emergency}) => [
    for (final k in _fields.keys.where(
      (key) => key.startsWith('emergency_') == emergency,
    )) ...[
      const SizedBox(height: 16),
      if (k == 'disability_type')
        DisabilityChoice(
          value: _inputs[k]!.text,
          onChanged: _busy
              ? null
              : (value) {
                  setState(() {
                    _inputs[k]!.text = value;
                    _dirty = true;
                    _error = null;
                  });
                },
        )
      else
        TextFormField(
          key: ValueKey('nav-$k'),
          controller: _inputs[k],
          enabled: !_busy,
          maxLength: _fields[k]!.$2,
          keyboardType: k.endsWith('phone')
              ? TextInputType.phone
              : TextInputType.text,
          textInputAction: k == 'emergency_phone'
              ? TextInputAction.done
              : TextInputAction.next,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: k == 'address' && _pin != null
                ? 'Address label (optional)'
                : _fields[k]!.$1,
            counterText: '',
            border: const OutlineInputBorder(),
            errorMaxLines: 3,
          ),
          onChanged: (_) => _markChanged(),
          validator: (value) {
            if (k == 'address' && _pin != null) {
              return ProfileAddress(value ?? '', _pin).encode().length > 200
                  ? 'Use a shorter address label to include the pin.'
                  : null;
            }
            return navigationFieldError(k, value);
          },
        ),
      if (k == 'address') ...[
        if (_pin != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.location_on, color: _teal),
            title: const Text('Address pin'),
            subtitle: Text(ProfileAddress.coordinates(_pin!)),
            trailing: IconButton(
              tooltip: 'Remove pin',
              icon: const Icon(Icons.close),
              onPressed: _busy ? null : () => _changePin(null),
            ),
          ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          style: panelActionStyle,
          key: const ValueKey('pick-address'),
          onPressed: _busy ? null : _pickAddress,
          icon: const Icon(Icons.map_outlined),
          label: Text(_pin == null ? 'Choose on map' : 'Move pin on map'),
        ),
        const Text(
          'Map tiles may reveal the area. The pin is saved only when you save this profile.',
          style: TextStyle(fontSize: 13, color: Color(0xff405f62)),
        ),
      ],
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final user = widget.store.session;
    return Scaffold(
      backgroundColor: const Color(0xffedf5f4),
      appBar: AppBar(
        title: const Text('Navigation profile'),
        backgroundColor: _ink,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1060),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: _ink,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.name,
                            style: const TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Mobility profile: ${profiles[user.profile] ?? "Choose one in Edit profile"}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xff96eadc),
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'To change your name or mobility profile, open Account and choose Edit profile.',
                            style: TextStyle(color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_busy)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Updating navigation profile',
                      ),
                    if (_loaded)
                      AdaptivePanels(
                        first: DetailPanel(
                          children: [
                            const PanelTitle(
                              Icons.person_outline,
                              'Your details',
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Your address and contact details stay in your account. Choosing a disability type does not change your routes.',
                            ),
                            ..._fieldsFor(emergency: false),
                          ],
                        ),
                        second: DetailPanel(
                          children: [
                            const PanelTitle(
                              Icons.contact_phone_outlined,
                              'Emergency contact',
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Ask before saving their details. No message is sent.',
                            ),
                            ..._fieldsFor(emergency: true),
                            const Divider(height: 36),
                            const PanelTitle(
                              Icons.place_outlined,
                              'Favourite destination',
                            ),
                            const SizedBox(height: 14),
                            if (!_available)
                              const Text(
                                'Saved point unavailable. Remove it or choose another point.',
                              ),
                            if (_names.isEmpty)
                              const Text(
                                'Campus points unavailable. Reopen this page to try again.',
                              ),
                            DropdownButtonFormField<int>(
                              key: ValueKey('nav-place-$_favorite-$_area'),
                              isExpanded: true,
                              initialValue: _available
                                  ? (_favorite ?? 0)
                                  : null,
                              decoration: const InputDecoration(
                                labelText: 'Campus point (optional)',
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: 0,
                                  child: Text('No favourite'),
                                ),
                                for (final p in _names.entries)
                                  DropdownMenuItem(
                                    value: p.key,
                                    child: Text(
                                      p.value,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: _busy
                                  ? null
                                  : (id) {
                                      setState(() {
                                        _favorite = id == 0 ? null : id;
                                        _area = _favorite == null
                                            ? null
                                            : widget.area;
                                        _dirty = true;
                                        _error = null;
                                      });
                                    },
                            ),
                          ],
                        ),
                      ),
                    Align(
                      alignment: Alignment.center,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_profileNotice != null &&
                                !_dirty &&
                                !_busy &&
                                _error == null)
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    _profileNotice!,
                                    style: const TextStyle(
                                      color: _teal,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            if (_error != null)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                child: Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    _error!,
                                    style: const TextStyle(
                                      color: Color(0xff922020),
                                    ),
                                  ),
                                ),
                              ),
                            if (!_loaded && !_busy)
                              OutlinedButton(
                                style: panelActionStyle,
                                onPressed: () => _run(),
                                child: const Text('Try again'),
                              ),
                            if (_loaded) ...[
                              const SizedBox(height: 16),
                              FilledButton(
                                style: panelActionStyle,
                                key: const ValueKey('save-navigation'),
                                onPressed:
                                    _busy || !_available || (_saved && !_dirty)
                                    ? null
                                    : _save,
                                child: Text(
                                  _saved && !_dirty
                                      ? 'Saved to account'
                                      : 'Save navigation profile',
                                ),
                              ),
                              if (_saved)
                                TextButton(
                                  onPressed: _busy ? null : _clear,
                                  child: const Text(
                                    'Remove navigation details',
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
