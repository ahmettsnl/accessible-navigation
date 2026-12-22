import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'data.dart';

class FloorViewer extends StatefulWidget {
  final Level floor;
  final List<Offset> active;
  final List<Offset> line;
  final String first;
  final String last;
  final String description;
  const FloorViewer({
    super.key,
    required this.floor,
    this.active = const [],
    required this.line,
    required this.first,
    required this.last,
    required this.description,
  });
  @override
  State<FloorViewer> createState() => _FloorViewerState();
}

class _FloorViewerState extends State<FloorViewer> {
  final transform = TransformationController();
  Size viewport = Size.zero;

  @override
  void dispose() {
    transform.dispose();
    super.dispose();
  }

  void center(Offset p, double scale) {
    final s = scale.clamp(0.03, 5.0).toDouble();
    transform.value = Matrix4.diagonal3Values(s, s, s)
      ..setTranslationRaw(
        viewport.width / 2 - p.dx * s,
        viewport.height / 2 - p.dy * s,
        0,
      );
  }

  void fit({bool all = false}) {
    if (viewport.isEmpty) {
      return;
    }
    var box = const Rect.fromLTRB(0, 320, 2048, 1130);
    if (!all && widget.line.isNotEmpty) {
      final xs = widget.line.map((p) => p.dx);
      final ys = widget.line.map((p) => p.dy);
      box = Rect.fromLTRB(
        xs.reduce(math.min),
        ys.reduce(math.min),
        xs.reduce(math.max),
        ys.reduce(math.max),
      ).inflate(165);
    }
    center(
      box.center,
      math.min(viewport.width / box.width, viewport.height / box.height),
    );
  }

  void zoom(double factor) {
    final centerPoint = transform.toScene(viewport.center(Offset.zero));
    center(centerPoint, transform.value.getColumn(0).length * factor);
  }

  @override
  void didUpdateWidget(FloorViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.floor != widget.floor ||
        oldWidget.description != widget.description) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          fit();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFFF2F6F6),
    child: Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, size) {
              if (viewport != size.biggest) {
                viewport = size.biggest;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    fit();
                  }
                });
              }
              return ClipRect(
                child: InteractiveViewer(
                  transformationController: transform,
                  constrained: false,
                  alignment: Alignment.topLeft,
                  minScale: 0.03,
                  maxScale: 5,
                  boundaryMargin: const EdgeInsets.all(double.infinity),
                  child: SizedBox(
                    width: 2048,
                    height: 1447,
                    child: ColoredBox(
                      color: Colors.white,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset(
                            widget.floor.asset,
                            fit: BoxFit.fill,
                            semanticLabel: 'Floor plan · ${widget.floor.label}',
                            errorBuilder: (_, error, stack) => const Center(
                              child: Text(
                                'Plan unavailable. Check the asset list in pubspec.yaml.',
                                style: TextStyle(fontSize: 28),
                              ),
                            ),
                          ),
                          ValueListenableBuilder<Matrix4>(
                            valueListenable: transform,
                            builder: (_, value, child) => CustomPaint(
                              painter: _Line(
                                widget.active,
                                widget.line,
                                widget.first,
                                widget.last,
                                value
                                    .getColumn(0)
                                    .length
                                    .clamp(0.12, 2.0)
                                    .toDouble(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Material(
          color: Colors.white,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Zoom out',
                onPressed: () => zoom(0.72),
                icon: const Icon(Icons.remove),
              ),
              IconButton(
                tooltip: 'Zoom in',
                onPressed: () => zoom(1.4),
                icon: const Icon(Icons.add),
              ),
              IconButton(
                tooltip: 'Fit entire plan',
                onPressed: () => fit(all: true),
                icon: const Icon(Icons.fit_screen),
              ),
              IconButton(
                tooltip: 'Focus on selection',
                onPressed: () => fit(),
                icon: const Icon(Icons.center_focus_strong),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Line extends CustomPainter {
  final List<Offset> points;
  final String first, last;
  final double scale;
  final List<Offset> active;
  _Line(this.active, this.points, this.first, this.last, this.scale);
  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) {
      return;
    }
    const blue = Color(0xFF344ACB);
    const teal = Color(0xFF00685E);
    final stroke = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (points.length > 1) {
      final path = Path()..addPolygon(points, false);
      canvas.drawPath(
        path,
        stroke
          ..color = Colors.white
          ..strokeWidth = 9 / scale,
      );
      canvas.drawPath(
        path,
        stroke
          ..color = blue
          ..strokeWidth = 5 / scale,
      );
    }

    if (active.isNotEmpty) {
      if (active.length > 1) {
        final highlight = Path()..addPolygon(active, false);
        canvas.drawPath(
          highlight,
          stroke
            ..color = Colors.white
            ..strokeWidth = 11 / scale,
        );
        canvas.drawPath(
          highlight,
          stroke
            ..color = teal
            ..strokeWidth = 7 / scale,
        );
      }
      canvas.drawCircle(
        active.last,
        18 / scale,
        Paint()
          ..color = const Color(0xFFBA5700)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 / scale,
      );
    }
    void pin(Offset p, String title, Color color) {
      canvas.drawCircle(p, 15 / scale, Paint()..color = Colors.white);
      canvas.drawCircle(p, 13 / scale, Paint()..color = color);
      final text = TextPainter(
        text: TextSpan(
          text: title,
          style: TextStyle(
            color: Colors.white,
            fontSize: 13 / scale,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, p - Offset(text.width / 2, text.height / 2));
      text.dispose();
    }

    pin(points.first, first, first == 'B' ? blue : teal);
    if (points.length > 1) {
      pin(points.last, last, blue);
    }
  }

  @override
  bool shouldRepaint(_Line oldDelegate) =>
      oldDelegate.active != active ||
      oldDelegate.points != points ||
      oldDelegate.first != first ||
      oldDelegate.last != last ||
      oldDelegate.scale != scale;
}
