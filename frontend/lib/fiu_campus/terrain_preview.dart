import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../fiu_pilot/api.dart' show StopPoint, profiles;
import 'terrain_data.dart';

const _ink = Color(0xff102e38);
const _teal = Color(0xff006d5f);
const _blue = Color(0xff304fc7);

String _signed(double n) => '${n > 0 ? '+' : ''}${n.toStringAsFixed(2)}';

class TerrainPreview extends StatefulWidget {
  const TerrainPreview({
    super.key,
    this.start,
    this.end,
    required this.profile,
  });
  final StopPoint? start, end;
  final String profile;

  @override
  State<TerrainPreview> createState() => _TerrainPreviewState();
}

class _TerrainPreviewState extends State<TerrainPreview> {
  late int a, b;
  int selected = 0;
  late bool example;

  @override
  void initState() {
    super.initState();
    final start = snapshotPoint(widget.start);
    final end = snapshotPoint(widget.end);
    example = start == null || end == null || start == end;
    a = example ? 12 : start!;
    b = example ? 9 : end!;
  }

  void change(int from, int to) => setState(() {
    a = from;
    b = to;
    selected = 0;
    example = false;
  });

  Widget picker(bool first) {
    final title = first ? 'A · Start' : 'B · End';
    return InputDecorator(
      decoration: InputDecoration(
        labelText: title,
        border: const OutlineInputBorder(),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          key: ValueKey(first ? 'terrainA' : 'terrainB'),
          value: first ? a : b,
          isExpanded: true,
          isDense: true,
          items: [
            for (final p in terrainPoints.entries)
              if (p.key != (first ? b : a))
                DropdownMenuItem(
                  value: p.key,
                  child: Text(p.value.label, overflow: TextOverflow.ellipsis),
                ),
          ],
          onChanged: (v) {
            if (v != null) change(first ? v : a, first ? b : v);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final paths = terrainPaths(a, b);
    final path = paths[selected];
    final profile = profiles[widget.profile] ?? 'Unknown profile';
    final text = Theme.of(context).textTheme;
    final short = path.legs.where((leg) => leg.metres < 30).length;
    return Scaffold(
      backgroundColor: const Color(0xffeff5f4),
      appBar: AppBar(
        backgroundColor: _ink,
        foregroundColor: Colors.white,
        title: const Text('FIU terrain preview'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Estimates only · Do not use for navigation.',
                    style: TextStyle(
                      color: Color(0xff794900),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$profile · Access unverified. This map snapshot ignores live reports and route settings. Clear width, kerbs and ramps are unknown.',
                  ),
                  const SizedBox(height: 16),
                  if (example)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 14),
                      child: Text(
                        'Example endpoints · Choose any two pilot points.',
                      ),
                    ),
                  picker(true),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      icon: const Icon(Icons.swap_vert),
                      label: const Text('Swap points'),
                      onPressed: () => change(b, a),
                    ),
                  ),
                  picker(false),
                  const SizedBox(height: 14),
                  if (paths.length > 1)
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (var i = 0; i < paths.length; i++)
                          ChoiceChip(
                            label: Text(
                              'Path ${i + 1} · ${paths[i].metres.toStringAsFixed(2)} m',
                            ),
                            selected: selected == i,
                            onSelected: (_) => setState(() => selected = i),
                          ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: _ink,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    padding: const EdgeInsets.all(18),
                    child: DefaultTextStyle.merge(
                      style: const TextStyle(color: Colors.white),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'MODEL HEIGHT · A TO B',
                            style: TextStyle(
                              color: Color(0xffa3efe0),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              '${path.metres.toStringAsFixed(2)} m · ${_signed(path.rise)} m net',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 21,
                              ),
                            ),
                          ),
                          Text('Net grade ${_signed(path.grade)}%'),
                          const SizedBox(height: 14),
                          ExcludeSemantics(
                            child: SizedBox(
                              height: 98,
                              child: CustomPaint(painter: _Plot(path)),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 12,
                            children: [
                              Text(
                                'A  ${terrainPoints[a]!.height.toStringAsFixed(2)} m',
                              ),
                              Text(
                                'B  ${terrainPoints[b]!.height.toStringAsFixed(2)} m',
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Vertical scale exaggerated. Lines join model points. Local slopes may be steeper.',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Section estimates', style: text.titleLarge),
                  const SizedBox(height: 4),
                  const Text(
                    'Grade uses height change divided by distance. Positive means uphill. Negative means downhill.',
                  ),
                  if (short > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Sections under 30 m: $short. Short sections are especially uncertain.',
                      ),
                    ),
                  const SizedBox(height: 12),
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final leg in path.legs) ...[
                            if (leg != path.legs.first)
                              const Divider(height: 26),
                            Text(
                              '${terrainPoints[leg.from]!.label} → ${terrainPoints[leg.to]!.label}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: _ink,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${leg.metres.toStringAsFixed(2)} m · ${_signed(leg.rise)} m · ${_signed(leg.grade)}%',
                              style: const TextStyle(
                                color: _teal,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (leg.metres < 30)
                              const Text('Short section · Low confidence'),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '28 Dec 2026 · archiMap 3D road model\n© OpenStreetMap contributors · ODbL\nhttps://www.openstreetmap.org/copyright',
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

class _Plot extends CustomPainter {
  const _Plot(this.path);
  final TerrainPath path;
  @override
  void paint(Canvas canvas, Size size) {
    final heights = [
      terrainPoints[path.legs.first.from]!.height,
      for (final leg in path.legs) terrainPoints[leg.to]!.height,
    ];
    final low = heights.reduce(math.min);
    final high = heights.reduce(math.max);
    final span = math.max(3.0, high - low);
    final mid = (high + low) / 2;
    final points = <Offset>[];
    double metres = 0;
    for (var i = 0; i < heights.length; i++) {
      if (i > 0) metres += path.legs[i - 1].metres;
      points.add(
        Offset(
          8 + (size.width - 16) * metres / path.metres,
          size.height / 2 - (heights[i] - mid) * (size.height - 20) / span,
        ),
      );
    }
    final line = Path()..addPolygon(points, false);
    canvas.drawPath(
      Path.from(line)
        ..lineTo(points.last.dx, size.height)
        ..lineTo(8, size.height)
        ..close(),
      Paint()..color = const Color(0x332ec4aa),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xff91ecda),
    );
    for (final p in points) {
      canvas.drawCircle(p, 4, Paint()..color = Colors.white);
    }
    for (final p in [points.first, points.last]) {
      canvas.drawCircle(p, 7, Paint()..color = Colors.white);
      canvas.drawCircle(
        p,
        5,
        Paint()..color = p == points.first ? _teal : _blue,
      );
    }
  }

  @override
  bool shouldRepaint(_Plot oldDelegate) => oldDelegate.path != path;
}
