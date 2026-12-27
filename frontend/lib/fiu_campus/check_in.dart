import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../fiu_pilot/campus_location.dart';

// A cluster of GPS fixes can prompt a question. It cannot establish injury.
class StillnessWindow {
  CampusFix? _anchor;
  DateTime? _last;
  Duration elapsed = Duration.zero;
  bool get hasSignal => _anchor != null;

  void reset() {
    _anchor = null;
    _last = null;
    elapsed = Duration.zero;
  }

  bool observe(CampusFix fix, DateTime now, Duration limit) {
    final stamp = fix.measuredAt;
    const gap = Duration(seconds: 20);
    if (limit <= Duration.zero ||
        !fix.accuracy.isFinite ||
        fix.accuracy <= 0 ||
        fix.accuracy > 12 ||
        !fix.lat.isFinite ||
        !fix.lon.isFinite ||
        fix.lat.abs() > 90 ||
        fix.lon.abs() > 180 ||
        now.difference(stamp) >= gap ||
        stamp.isAfter(now.add(const Duration(seconds: 2)))) {
      reset();
      return false;
    }
    final previous = _last, origin = _anchor;
    if (previous != null && !stamp.isAfter(previous)) {
      return false;
    }
    if (origin == null ||
        previous == null ||
        stamp.difference(previous) >= gap ||
        origin.metresTo(fix.lat, fix.lon) > 12) {
      _anchor = fix;
    }
    _last = stamp;
    elapsed = stamp.difference(_anchor!.measuredAt);
    if (elapsed < limit) {
      return false;
    }
    reset();
    return true;
  }
}

class CheckInSettings extends StatelessWidget {
  const CheckInSettings({
    super.key,
    required this.minutes,
    required this.onChange,
  });
  final int minutes;
  final ValueChanged<int> onChange;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xffeff6f5),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Inactivity check-in',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        const SizedBox(height: 6),
        const Text(
          'Ask if I’m okay when GPS shows little movement. Only while tracking on this screen. Weak or missing GPS resets the timer.',
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final m in [0, 1, 3, 5, 10])
              ChoiceChip(
                label: Text(m == 0 ? 'Off' : '$m min'),
                selected: minutes == m,
                onSelected: (_) => onChange(m),
              ),
          ],
        ),
        const Text(
          'No automatic alerts to other people. This is not a fall detector.',
        ),
        TextButton.icon(
          onPressed: () => showCheckIn(context, demo: true),
          icon: const Icon(Icons.play_circle_outline),
          label: const Text('Try check-in demo'),
        ),
      ],
    ),
  );
}

Future<bool> showCheckIn(BuildContext context, {bool demo = false}) async {
  final answer = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _Prompt(demo: demo),
  );
  return !demo && answer == true;
}

class _Prompt extends StatefulWidget {
  const _Prompt({required this.demo});
  final bool demo;
  @override
  State<_Prompt> createState() => _PromptState();
}

class _PromptState extends State<_Prompt> {
  late int seconds = widget.demo ? 5 : 0;
  Timer? clock;
  bool example = false;
  @override
  void initState() {
    super.initState();
    if (widget.demo) {
      clock = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || seconds <= 0) {
          timer.cancel();
          return;
        }
        setState(() => seconds--);
        if (seconds == 0) {
          timer.cancel();
        }
      });
    }
  }

  @override
  void dispose() {
    clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final waiting = seconds > 0;
    final heading = waiting
        ? 'Simulating inactivity…'
        : example
        ? 'SOS preview'
        : 'Are you okay?';
    return AlertDialog(
      scrollable: true,
      icon: const Icon(
        Icons.health_and_safety_outlined,
        color: Color(0xff9e3025),
        size: 40,
      ),
      title: Semantics(liveRegion: true, child: Text(heading)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.demo)
            const Text(
              'DEMO · No GPS, calls or messages',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          const SizedBox(height: 10),
          if (waiting) ...[
            LinearProgressIndicator(value: (5 - seconds) / 5),
            const SizedBox(height: 10),
            Text('Check-in in $seconds s'),
          ] else if (example)
            const Text(
              'In a real check-in you can open the dialer or prepare a text for your contact. Nobody was contacted.',
            )
          else ...[
            Text(
              widget.demo
                  ? 'This is a practice check-in.'
                  : 'GPS showed little movement. Tracking has stopped.',
            ),
            const Text('No one is notified, even if you do not respond.'),
          ],
          const SizedBox(height: 18),
          if (waiting || example)
            OutlinedButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(waiting ? 'Cancel demo' : 'End practice'),
            )
          else ...[
            FilledButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('I’m okay'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                if (widget.demo) {
                  setState(() => example = true);
                  return;
                }
                Navigator.pop(context, true);
              },
              child: Text(widget.demo ? 'Preview SOS' : 'Open SOS options'),
            ),
          ],
        ],
      ),
    );
  }
}
