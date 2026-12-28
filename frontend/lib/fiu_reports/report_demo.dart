import 'package:material_ui/material_ui.dart';

import '../adaptive_panels.dart';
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
              constraints: const BoxConstraints(maxWidth: 1140),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: _ink,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'DEMO · Fictional paths and reports',
                          style: TextStyle(
                            color: Color(0xff96eadc),
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'No live changes. Closing this screen clears the sample.',
                          style: TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  AdaptivePanels(
                    firstShare: .39,
                    first: DetailPanel(
                      children: [
                        const PanelTitle(Icons.flag_outlined, 'Sample report'),
                        const Divider(height: 30),
                        Semantics(
                          liveRegion: true,
                          child: Text(label, style: _title),
                        ),
                        Text(message, style: const TextStyle(color: _muted)),
                        if (status != null) _gap,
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
                        if (effect != null) const SizedBox(height: 6),
                        if (effect != null)
                          Text(
                            effect!.summary,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        _gap,
                        if (status == null)
                          FilledButton.icon(
                            style: panelActionStyle,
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
                                style: panelActionStyle,
                                onPressed: () => decide('approved'),
                                child: const Text('Approve'),
                              ),
                              OutlinedButton(
                                style: panelActionStyle,
                                onPressed: () => decide('rejected'),
                                child: const Text('Reject'),
                              ),
                            ],
                          )
                        else if (status == 'approved')
                          OutlinedButton(
                            style: panelActionStyle,
                            onPressed: () => decide('resolved'),
                            child: const Text('Resolve'),
                          )
                        else
                          OutlinedButton(
                            style: panelActionStyle,
                            onPressed: reset,
                            child: const Text('Start over'),
                          ),
                      ],
                    ),
                    second: DetailPanel(
                      children: [
                        const PanelTitle(Icons.alt_route, 'Compare routes'),
                        _gap,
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
                        Container(
                          decoration: BoxDecoration(
                            color: const Color(0xffeff8f6),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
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
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: _ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _gap,
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            path.direct == null
                                ? 'The direct path is blocked for this profile. The detour is open.'
                                : path.detour
                                ? 'The detour costs less than the direct path for this profile.'
                                : path.direct == 70
                                ? 'Both paths cost the same. The direct path wins the tie.'
                                : 'The direct path costs less for this profile.',
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'These costs are examples. They do not measure distance.',
                          style: TextStyle(color: _muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.standard,
                        minimumSize: const Size(200, 46),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('End demo'),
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
