import 'package:material_ui/material_ui.dart';

import '../fiu_pilot/api.dart' show profiles;
import 'report_api.dart' show Report;
import 'report_impact.dart';
import 'review_dialog.dart';

const _ink = Color(0xff102e38);
const _teal = Color(0xff006d5f);
const _muted = Color(0xff45606a);
const _gap = SizedBox(height: 12);
const _title = TextStyle(
  fontSize: 19,
  color: _ink,
  fontWeight: FontWeight.bold,
);

/// Fictional graph. Its two paths cost 40 and 70 units respectively.
({bool detour, double? direct}) samplePath(
  ReportImpact? effect,
  String profile,
) {
  final applies =
      effect != null &&
      (effect.mode == ImpactMode.full || effect.affected.contains(profile));
  final double? direct = !applies
      ? 40.0
      : effect.multiplier == null
      ? null
      : 40.0 * effect.multiplier!;
  return (detour: direct == null || direct > 70, direct: direct);
}

class ReportDemo extends StatefulWidget {
  const ReportDemo({super.key});
  @override
  State<ReportDemo> createState() => _ReportDemoState();
}

class _ReportDemoState extends State<ReportDemo> {
  static const sample = Report(
    1,
    1,
    'temporary_obstacle',
    'pending',
    'Temporary barrier on a sample path.',
  );
  String profile = 'wheelchair';
  String? status;
  ReportImpact? effect;
  void reset() {
    setState(() {
      profile = 'wheelchair';
      status = null;
      effect = null;
    });
  }

  Future<void> decide(String next) async {
    final decision = await askReview(context, sample, next, demo: true);
    if (!mounted || decision == null) {
      return;
    }
    setState(() {
      status = next;
      effect = decision.impact;
    });
  }

  Widget section(List<Widget> children) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
    ),
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final path = samplePath(effect, profile);
    final pending = status == 'pending';
    final label = switch (status) {
      'pending' => 'Pending review',
      'approved' => 'Approved',
      'resolved' => 'Resolved',
      'rejected' => 'Rejected',
      _ => 'Ready to submit',
    };
    final message = switch (status) {
      'pending' => '1 awaiting review · 0% reviewed',
      'approved' ||
      'resolved' ||
      'rejected' => '0 awaiting review · 100% reviewed',
      _ => 'No sample reports yet',
    };
    return Scaffold(
      backgroundColor: const Color(0xffedf5f4),
      appBar: AppBar(
        backgroundColor: _ink,
        foregroundColor: Colors.white,
        title: const Text('Report demo'),
        actions: [
          IconButton(
            tooltip: 'Reset demo',
            onPressed: reset,
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'DEMO · Fictional paths and reports',
                    style: TextStyle(color: _teal, fontWeight: FontWeight.bold),
                  ),
                  const Text(
                    'No live changes. Closing this screen clears the sample.',
                    style: TextStyle(color: _muted),
                  ),
                  _gap,
                  section([
                    Semantics(
                      liveRegion: true,
                      child: Text(label, style: _title),
                    ),
                    Text(message, style: const TextStyle(color: _muted)),
                    _gap,
                    if (status != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: LinearProgressIndicator(
                          value: pending ? 0 : 1,
                          minHeight: 8,
                          backgroundColor: const Color(0xffb87310),
                          color: _teal,
                          semanticsLabel: 'Sample reports reviewed',
                        ),
                      ),
                    _gap,
                    const Text(
                      'Temporary barrier on the direct path from A to B.',
                    ),
                    if (effect != null)
                      Text(
                        effect!.summary,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    _gap,
                    if (status == null)
                      FilledButton.icon(
                        icon: const Icon(Icons.flag_outlined),
                        onPressed: () => setState(() {
                          status = 'pending';
                        }),
                        label: const Text('Submit sample report'),
                      )
                    else if (pending)
                      Wrap(
                        spacing: 10,
                        children: [
                          FilledButton(
                            onPressed: () => decide('approved'),
                            child: const Text('Approve'),
                          ),
                          OutlinedButton(
                            onPressed: () => decide('rejected'),
                            child: const Text('Reject'),
                          ),
                        ],
                      )
                    else if (status == 'approved')
                      OutlinedButton(
                        onPressed: () => decide('resolved'),
                        child: const Text('Resolve'),
                      )
                    else
                      OutlinedButton(
                        onPressed: reset,
                        child: const Text('Start over'),
                      ),
                  ]),
                  section([
                    const Text('Compare routes', style: _title),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final p in profiles.entries)
                          ChoiceChip(
                            key: ValueKey('demo-${p.key}'),
                            label: Text(p.value),
                            selected: profile == p.key,
                            onSelected: (_) => setState(() {
                              profile = p.key;
                            }),
                          ),
                      ],
                    ),
                    _gap,
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        "${profiles[profile]} · ${path.detour ? 'Detour' : 'Direct path'}",
                        style: const TextStyle(
                          color: _teal,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 136,
                      child: ExcludeSemantics(
                        child: CustomPaint(
                          painter: _RouteSketch(
                            path.detour,
                            path.direct == null,
                          ),
                        ),
                      ),
                    ),
                    Text(
                      "Direct path: ${path.direct == null ? 'blocked' : path.direct!.round()} · Detour: 70",
                    ),
                    const Text(
                      'The lower cost wins. Values are example costs, not distances.',
                      style: TextStyle(color: _muted),
                    ),
                  ]),
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('End demo'),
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

class _RouteSketch extends CustomPainter {
  final bool detour, blocked;
  const _RouteSketch(this.detour, this.blocked);
  @override
  void paint(Canvas canvas, Size size) {
    final a = const Offset(21, 36), b = Offset(size.width - 21, 36);
    final mid = Offset(size.width / 2, 36);
    final line = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final direct = Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy);
    final via = Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(size.width * .3, 109)
      ..lineTo(size.width * .7, 109)
      ..lineTo(b.dx, b.dy);
    canvas.drawPath(
      detour ? direct : via,
      line
        ..color = const Color(0xff9aafb3)
        ..strokeWidth = 4,
    );
    canvas.drawPath(
      detour ? via : direct,
      line
        ..color = _teal
        ..strokeWidth = 7,
    );
    if (blocked) {
      canvas.drawCircle(mid, 13, Paint()..color = const Color(0xffa22931));
      canvas.drawLine(
        mid - const Offset(6, 0),
        mid + const Offset(6, 0),
        line
          ..strokeWidth = 4
          ..color = Colors.white,
      );
    }
    for (final p in [(a, 'A', _ink), (b, 'B', const Color(0xff344cb0))]) {
      canvas.drawCircle(p.$1, 19, Paint()..color = p.$3);
      final text = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: p.$2,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      )..layout();
      text.paint(canvas, p.$1 - Offset(text.width / 2, text.height / 2));
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(_RouteSketch old) =>
      old.detour != detour || old.blocked != blocked;
}
