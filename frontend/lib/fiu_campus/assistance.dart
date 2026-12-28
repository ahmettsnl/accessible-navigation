import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../fiu_pilot/campus_location.dart';
import 'check_in.dart';

typedef HelpContact = ({String name, String phone});
typedef ContactReader = Future<HelpContact?> Function();

const _red = Color(0xffa42628);
const _ink = Color(0xff102e38);
const _draft = 'I need help. Please call me.';

String? helpNumber(String input) {
  final n = input.trim().replaceAll(RegExp(r'[ ()-]'), '');
  return RegExp(r'^[+]?[0-9]{7,15}$').hasMatch(n) ? n : null;
}

String helpMessage(CampusFix? pin) {
  if (pin == null) {
    return _draft;
  }
  return '$_draft Approximate position: ${pin.lat.toStringAsFixed(6)}, '
      '${pin.lon.toStringAsFixed(6)} (GPS ±${pin.accuracy.ceil()} m, '
      '${pin.measuredAt.toUtc().toIso8601String().split(".").first} UTC).';
}

Future<void> openAssistance(BuildContext context, ContactReader? contact) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AssistancePage(readContact: contact),
      ),
    );

class SosButton extends StatelessWidget {
  const SosButton({super.key, required this.onPressed});
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Center(
    widthFactor: 1,
    child: IconButton(
      key: const ValueKey('openSOS'),
      onPressed: onPressed,
      tooltip: 'SOS · Contact someone',
      padding: const EdgeInsets.all(3),
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      icon: Container(
        height: 34,
        width: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _red,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: const Color(0xffffc7bf)),
        ),
        child: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'SOS',
            style: TextStyle(
              fontSize: 16,
              letterSpacing: 0.3,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
        ),
      ),
    ),
  );
}

class AssistancePage extends StatefulWidget {
  const AssistancePage({
    super.key,
    this.readContact,
    this.readFix,
    this.openApp,
    this.browserMode = kIsWeb,
    this.copyDraft,
  });
  final bool browserMode;
  final Future<void> Function(String)? copyDraft;
  final ContactReader? readContact;
  final LocationReader? readFix;
  final Future<bool> Function(Uri)? openApp;
  @override
  State<AssistancePage> createState() => _AssistancePageState();
}

class _AssistancePageState extends State<AssistancePage>
    with WidgetsBindingObserver {
  final phone = TextEditingController();
  String? name, contactNote, locationNote, outcome;
  CampusFix? pin;
  Timer? expiry;
  bool locating = false, loading = false, opening = false;
  int edit = 0, revision = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    phone.dispose();
    expiry?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      if (pin != null || locating) {
        _clearPin('Location removed. Add a new one if needed.');
      }
    }
  }

  Future<void> _load() async {
    final read = widget.readContact;
    if (read == null || loading) {
      return;
    }
    final token = ++edit;
    setState(() {
      loading = true;
      contactNote = null;
      outcome = null;
    });
    try {
      final saved = await read();
      if (!mounted || token != edit) {
        return;
      }
      final digits = saved == null ? null : helpNumber(saved.phone);
      if (saved == null || digits == null) {
        setState(
          () => contactNote = 'No usable saved contact. Enter a phone number.',
        );
        return;
      }
      setState(() {
        phone.text = digits;
        name = saved.name;
      });
    } catch (_) {
      if (mounted && token == edit) {
        setState(
          () => contactNote =
              'Could not load your contact. Enter a number or sign in again.',
        );
      }
    } finally {
      if (mounted && token == edit) {
        setState(() => loading = false);
      }
    }
  }

  void _clearPin([String? reason]) {
    revision++;
    expiry?.cancel();
    setState(() {
      locating = false;
      pin = null;
      locationNote = reason;
      outcome = null;
    });
  }

  static const _life = Duration(seconds: 60);
  bool _fresh(CampusFix value) {
    final age = DateTime.now().difference(value.measuredAt);
    return !age.isNegative && age < _life;
  }

  Future<void> _addPin() async {
    final token = ++revision;
    setState(() {
      locating = true;
      locationNote = null;
      outcome = null;
    });
    try {
      final reading = await (widget.readFix ?? readCampusFix)().timeout(
        const Duration(seconds: 30),
      );
      if (!mounted || token != revision) {
        return;
      }
      reading.validate();
      if (!_fresh(reading)) {
        _clearPin('No fresh reading. Try again or leave location out.');
        return;
      }
      setState(() {
        pin = reading;
        locating = false;
      });
      expiry = Timer(_life - DateTime.now().difference(reading.measuredAt), () {
        if (mounted && token == revision) {
          _clearPin('Location expired. Add a new one if needed.');
        }
      });
    } catch (_) {
      if (mounted && token == revision) {
        _clearPin(
          'No reliable location. Check GPS and permissions or continue without it.',
        );
      }
    }
  }

  Future<void> _copyMessage() async {
    if (!widget.browserMode || opening || locating) {
      return;
    }
    final selected = pin;
    if (selected != null && !_fresh(selected)) {
      _clearPin('Location expired. Check the draft and try again.');
      return;
    }
    final value = helpMessage(selected);
    final version = revision;
    setState(() {
      opening = true;
      outcome = null;
    });
    String message;
    try {
      final copy = widget.copyDraft;
      if (copy == null) {
        await Clipboard.setData(ClipboardData(text: value));
      } else {
        await copy(value);
      }
      message = 'Draft copied. Paste it into your messaging app to send it.';
    } catch (_) {
      message = 'Clipboard unavailable. Select the message above and copy it manually.';
    }
    if (!mounted) {
      return;
    }
    setState(() {
      opening = false;
      if (revision == version) {
        outcome = message;
      }
    });
  }

  Future<void> _launch(bool sms) async {
    final number = helpNumber(phone.text);
    if (number == null || opening || (sms && locating)) {
      return;
    }
    FocusScope.of(context).unfocus();
    final selected = sms ? pin : null;
    final content = helpMessage(selected);
    final approved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(sms ? 'Prepare this message?' : 'Open phone app?'),
        scrollable: true,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(number, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            if (sms) Text(content),
            const SizedBox(height: 10),
            Text(
              sms
                  ? 'The number and text will be shared with your messaging app. Check the draft before sending.'
                  : 'Confirm the call in your phone app. No GPS details are included.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(sms ? 'Open messages' : 'Open phone'),
          ),
        ],
      ),
    );
    if (!mounted || approved != true || helpNumber(phone.text) != number) {
      return;
    }
    if (selected != null && (!identical(pin, selected) || !_fresh(selected))) {
      _clearPin('Location expired. Check the draft and try again.');
      return;
    }
    if (locating) {
      _clearPin();
    }
    edit++;
    setState(() {
      opening = true;
      loading = false;
      outcome = null;
    });
    final action = sms
        ? Uri.parse('sms:$number?body=${Uri.encodeComponent(content)}')
        : Uri(scheme: 'tel', path: number);
    bool ok = false;
    try {
      final open = widget.openApp;
      ok = open == null
          ? await launchUrl(action, mode: LaunchMode.externalApplication)
          : await open(action);
    } catch (_) {
      ok = false;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      opening = false;
      outcome = ok ? 'App requested. No call or delivery is confirmed here.' : 'Could not open the app. Use the number or copy the draft manually.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final number = helpNumber(phone.text);
    final ready = number != null && !opening;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: _ink,
        foregroundColor: Colors.white,
        title: const Text('SOS assistance'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Contact someone you trust',
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'You choose whom to contact. This app does not dispatch help or send automatic alerts.',
                    ),
                    const SizedBox(height: 16),
                    if (widget.readContact != null)
                      OutlinedButton.icon(
                        onPressed: loading || opening ? null : _load,
                        icon: const Icon(Icons.person_outline),
                        label: Text(
                          loading ? 'Loading…' : 'Use saved emergency contact',
                        ),
                      ),
                    if (contactNote != null)
                      Semantics(liveRegion: true, child: Text(contactNote!)),
                    if (name != null)
                      Text(
                        name!,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const ValueKey('sosNumber'),
                      controller: phone,
                      keyboardType: TextInputType.phone,
                      enabled: !opening,
                      decoration: InputDecoration(
                        labelText: 'Contact phone number',
                        helperText: 'For this screen only',
                        errorText: phone.text.isNotEmpty && number == null
                            ? 'Enter 7–15 digits, with an optional +.'
                            : null,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {
                        edit++;
                        loading = false;
                        name = null;
                        contactNote = null;
                        outcome = null;
                      }),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _red,
                        minimumSize: const Size(48, 50),
                      ),
                      onPressed: ready ? () => _launch(false) : null,
                      icon: const Icon(Icons.phone_outlined),
                      label: const Text('Call contact'),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        color: const Color(0xffeaf5f3),
                      ),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Message preview',
                            style: TextStyle(
                              color: _ink,
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                            ),
                          ),
                          const SizedBox(height: 6),
                          SelectableText(helpMessage(pin)),
                          if (widget.browserMode) ...[
                            const SizedBox(height: 8),
                            const Text(
                              'Calls and SMS need a compatible app. You can also copy this draft and paste it into a message.',
                            ),
                            if (pin != null)
                              const Text(
                                'The clipboard may keep your location after the preview expires.',
                              ),
                            OutlinedButton.icon(
                              key: const ValueKey('copyWebDraft'),
                              onPressed: locating || opening
                                  ? null
                                  : _copyMessage,
                              icon: const Icon(Icons.copy_outlined),
                              label: Text(
                                pin == null
                                    ? 'Copy message'
                                    : 'Copy message with location',
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          if (locationNote != null)
                            Semantics(
                              liveRegion: true,
                              child: Text(locationNote!),
                            ),
                          TextButton.icon(
                            onPressed: opening
                                ? null
                                : locating || pin != null
                                ? () => _clearPin()
                                : _addPin,
                            icon: Icon(
                              pin == null && !locating
                                  ? Icons.my_location
                                  : Icons.close,
                            ),
                            label: Text(
                              locating
                                  ? 'Cancel location request'
                                  : pin == null
                                  ? 'Add my location'
                                  : 'Remove location',
                            ),
                          ),
                          if (pin != null)
                            const Text(
                              'This pin expires after 60 seconds here. An external draft can keep it.',
                            ),
                          FilledButton.icon(
                            onPressed: ready && !locating
                                ? () => _launch(true)
                                : null,
                            icon: const Icon(Icons.sms_outlined),
                            label: const Text('Prepare SMS'),
                          ),
                        ],
                      ),
                    ),
                    if (outcome != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(outcome!),
                        ),
                      ),
                    const SizedBox(height: 16),
                    const Divider(),
                    TextButton.icon(
                      onPressed: opening || locating || loading
                          ? null
                          : () => showCheckIn(context, demo: true),
                      icon: const Icon(Icons.play_circle_outline),
                      label: const Text('Try check-in demo'),
                    ),
                    const Text(
                      'For real check-ins, choose an interval in Route check before starting GPS.',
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
