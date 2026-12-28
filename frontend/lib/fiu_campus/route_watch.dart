import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';

import '../fiu_pilot/api.dart';
import '../fiu_pilot/campus_location.dart';
import 'route_distance.dart';
import 'assistance.dart';
import 'check_in.dart';

const _teal = Color(0xff006d5f);
const _ink = Color(0xff102e38);
const _blue = Color(0xff304fc7);
const _red = Color(0xff9f2f21);

typedef RouteUpdate = ({Journey journey, double gap, double accuracy});

Stream<CampusFix> _positions() {
  return Geolocator.getPositionStream(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 0,
    ),
  ).map((p) => CampusFix(p.latitude, p.longitude, p.accuracy, p.timestamp));
}

Future<void> _permission(bool Function() current) async {
  if (kIsWeb) {
    return;
  }
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const LocationProblem('Turn on location services and try again.');
  }
  var permission = await Geolocator.checkPermission();
  if (!current()) {
    return;
  }
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever) {
    throw const LocationProblem(
      'Location access denied. Check device permissions.',
    );
  }
}

class RouteWatchPage extends StatefulWidget {
  const RouteWatchPage({
    super.key,
    required this.route,
    required this.destination,
    required this.profile,
    required this.nearNetwork,
    required this.recalculate,
    this.readings,
    this.clock,
    this.readContact,
  });
  final DateTime Function()? clock;
  final Journey route;
  final ContactReader? readContact;
  final String destination, profile;
  final bool Function(CampusFix) nearNetwork;
  final Future<RouteUpdate> Function(CampusFix) recalculate;
  final Stream<CampusFix> Function()? readings;

  @override
  State<RouteWatchPage> createState() => _RouteWatchPageState();
}

class _RouteWatchPageState extends State<RouteWatchPage>
    with WidgetsBindingObserver {
  late final shape = RouteShape([
    for (final p in widget.route.points)
      (lat: p.position.latitude, lon: p.position.longitude),
  ]);
  late final samples = shape.samples();
  RouteSignal signal = RouteSignal();
  StreamSubscription<CampusFix>? subscription;
  Timer? expiry, timeout;
  int generation = 0;
  bool active = false, sending = false;
  int? demo;
  CampusFix? fix;
  MetrePoint? dot;
  WatchStatus? status;
  String? message;

  final stillness = StillnessWindow();
  int intervalMinutes = 0;

  void _sos() {
    if (active) {
      _stop('GPS stopped. Start again when ready.');
    }
    openAssistance(context, widget.readContact);
  }

  Future<void> _checkIn() async {
    if (!mounted || !active || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _stop('Check-in finished. Start tracking again when ready.');
    final help = await showCheckIn(context);
    if (mounted && help && ModalRoute.of(context)?.isCurrent == true) {
      _sos();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _cancel() {
    stillness.reset();
    generation++;
    expiry?.cancel();
    timeout?.cancel();
    unawaited(subscription?.cancel());
    subscription = null;
    active = sending = false;
    demo = null;
    fix = null;
    dot = null;
    status = null;
    signal = RouteSignal();
  }

  void _stop([String? note]) {
    setState(() {
      _cancel();
      message = note;
    });
  }

  // The notification shade and permission dialogs can take focus while
  // the route screen is still visible. Stop only when it leaves the screen.
  bool _isBackground(AppLifecycleState? state) =>
      state == AppLifecycleState.hidden ||
      state == AppLifecycleState.paused ||
      state == AppLifecycleState.detached;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if ((active || sending) && _isBackground(state)) {
      _stop('GPS stopped. Start again when ready.');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancel();
    super.dispose();
  }

  bool _valid(int id) => mounted && id == generation;

  void _armTimeout(int id) {
    timeout?.cancel();
    timeout = Timer(const Duration(seconds: 45), () {
      if (_valid(id)) {
        _stop('No recent GPS signal. Try again outdoors.');
      }
    });
  }

  Future<void> _start() async {
    if (active || sending || demo != null) {
      return;
    }
    _stop();
    setState(() => active = true);
    final id = generation;
    _armTimeout(id);
    void fail() {
      if (_valid(id)) {
        _stop('GPS unavailable. Check permissions and try again.');
      }
    }

    try {
      if (widget.readings == null) {
        await _permission(() => _valid(id));
      }
      if (!_valid(id)) {
        return;
      }
      final life = WidgetsBinding.instance.lifecycleState;
      if (_isBackground(life)) {
        _stop('GPS stopped. Start again when ready.');
        return;
      }
      subscription = (widget.readings ?? _positions)().listen(
        (value) {
          if (_valid(id)) {
            _read(value, id);
          }
        },
        onError: (Object _) => fail(),
        onDone: fail,
        cancelOnError: true,
      );
    } on LocationProblem catch (e) {
      if (_valid(id)) {
        _stop(e.message);
      }
    } catch (_) {
      fail();
    }
  }

  void _uncertain() {
    stillness.reset();
    signal.loseSignal();
    setState(() {
      dot = null;
      fix = null;
      status = WatchStatus.uncertain;
    });
  }

  void _read(CampusFix reading, int id) {
    final now = widget.clock?.call() ?? DateTime.now();
    final stamp = reading.measuredAt;
    if (!reading.lat.isFinite ||
        !reading.lon.isFinite ||
        reading.lat.abs() > 90 ||
        reading.lon.abs() > 180 ||
        !RouteSignal.usable(reading.accuracy, stamp, now)) {
      _uncertain();
      return;
    }
    final p = shape.project((lat: reading.lat, lon: reading.lon));
    final value = signal.update(
      distance: shape.distance(p),
      toEnd: shape.toEnd(p),
      accuracy: reading.accuracy,
      stamp: stamp,
      now: now,
    );
    if (value == null) {
      return;
    }
    if (stillness.observe(reading, now, Duration(minutes: intervalMinutes))) {
      unawaited(_checkIn());
      return;
    }
    _armTimeout(id);
    expiry?.cancel();
    expiry = Timer(RouteSignal.lifetime - now.difference(stamp), () {
      if (_valid(id)) {
        _uncertain();
      }
    });
    setState(() {
      dot = p;
      fix = reading;
      status = value;
    });
  }

  void _sample(int index) {
    final p = samples[index];
    final time = DateTime.utc(2026).add(Duration(seconds: index * 4));
    setState(() {
      message = null;
      demo = index;
      dot = p;
      status = signal.update(
        distance: shape.distance(p),
        toEnd: shape.toEnd(p),
        accuracy: 4,
        stamp: time,
        now: time,
      );
    });
  }

  Future<void> _recalculate() async {
    final reading = fix;
    if (!active ||
        demo != null ||
        status != WatchStatus.away ||
        reading == null ||
        !widget.nearNetwork(reading)) {
      return;
    }
    if (!RouteSignal.usable(
      reading.accuracy,
      reading.measuredAt,
      DateTime.now(),
    )) {
      _uncertain();
      return;
    }
    _stop();
    setState(() => sending = true);
    final id = generation;
    try {
      final updated = await widget.recalculate(reading);
      if (!mounted ||
          generation != id ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      Navigator.of(context).pop(updated);
    } catch (e) {
      if (!_valid(id)) {
        return;
      }
      final why = e is PilotError ? e.message : 'Could not recalculate.';
      _stop('$why Your previous route was kept.');
    }
  }

  String get headline {
    if (sending) {
      return 'Updating route…';
    }
    return switch (status) {
      WatchStatus.close => 'Near the route',
      WatchStatus.nearEnd => 'Near the destination',
      WatchStatus.checking => 'Checking a possible deviation…',
      WatchStatus.away => 'You may be off route',
      WatchStatus.uncertain => 'GPS uncertain. Waiting for a better signal.',
      null => active ? 'Waiting for GPS…' : 'GPS off',
    };
  }

  @override
  Widget build(BuildContext context) {
    final sample = demo;
    final away = status == WatchStatus.away;
    final current = dot;
    final far = current != null && shape.distance(current) > 150;
    final nearby = fix != null && widget.nearNetwork(fix!);
    final accent = away ? _red : _teal;
    return PopScope<RouteUpdate>(
      onPopInvokedWithResult: (popped, _) {
        if (popped) {
          _cancel();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: _ink,
          foregroundColor: Colors.white,
          title: const Text('Route check'),
          actions: [
            if (sample == null && !sending) SosButton(onPressed: _sos),
            if (active)
              IconButton(
                tooltip: 'Stop GPS',
                icon: const Icon(Icons.stop_circle_outlined),
                onPressed: () => _stop('GPS stopped.'),
              ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 580),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Pilot · Paths are unverified. Do not use for live navigation.',
                        style: TextStyle(
                          color: Color(0xff774300),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        widget.destination,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 21,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${widget.profile} · ${widget.route.metres.toStringAsFixed(1)} m planned',
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          color: away
                              ? const Color(0xffffede7)
                              : const Color(0xffe6f5f1),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (sample != null)
                              Text(
                                'DEMO · ${sample + 1}/${samples.length} · GPS off',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                headline,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 19,
                                  color: accent,
                                ),
                              ),
                            ),
                            if (current != null) ...[
                              Text(
                                '${shape.distance(current).round()} m from route · '
                                '${shape.toEnd(current).round()} m straight to destination',
                              ),
                              if (fix != null)
                                Text('GPS accuracy ±${fix!.accuracy.ceil()} m'),
                            ],
                            if (away && sample == null && !nearby)
                              const Text(
                                'Outside the route network. No campus point within 50 m.',
                              ),
                            if (far)
                              const Text('Position outside this diagram.'),
                            if (message != null)
                              Semantics(
                                liveRegion: true,
                                child: Text(message!),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          color: const Color(0xfff1f5f6),
                        ),
                        child: SizedBox(
                          height: 165,
                          child: ExcludeSemantics(
                            child: CustomPaint(
                              painter: _Sketch(
                                shape.path,
                                far ? null : current,
                                away,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Route outline · North up · A start / B destination',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: _ink, fontSize: 13),
                      ),
                      const SizedBox(height: 14),
                      if (sample != null) ...[
                        if (sample + 1 < samples.length)
                          FilledButton(
                            onPressed: () => _sample(sample + 1),
                            child: const Text('Next sample'),
                          ),
                        OutlinedButton(
                          onPressed: () => _stop(),
                          child: const Text('End demo'),
                        ),
                      ] else if (active) ...[
                        if (intervalMinutes > 0)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              stillness.hasSignal
                                  ? 'Little movement · ${stillness.elapsed.inSeconds} / ${intervalMinutes * 60} s'
                                  : 'Check-in waiting for fresh GPS (±12 m or better).',
                            ),
                          ),
                        if (away && nearby) ...[
                          const Text(
                            'Recalculating sends this GPS reading to the route server and stops tracking. Your destination and mobility settings stay the same.',
                          ),
                          FilledButton(
                            onPressed: _recalculate,
                            child: const Text('Recalculate route'),
                          ),
                        ],
                        OutlinedButton.icon(
                          onPressed: () => _stop('GPS stopped.'),
                          icon: const Icon(Icons.stop),
                          label: const Text('Stop tracking'),
                        ),
                      ] else if (!sending) ...[
                        const Text(
                          'GPS runs only on this screen. Readings are checked on this device. Only an explicit recalculation sends a reading to the route server.',
                        ),
                        const SizedBox(height: 8),
                        if (kIsWeb)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 8),
                            child: Text(
                              'Allow location for this site and keep this tab visible. A computer may give only an approximate position.',
                            ),
                          ),
                        FilledButton.icon(
                          onPressed: _start,
                          icon: const Icon(Icons.my_location),
                          label: const Text('Start tracking'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _sample(0),
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Try demo without GPS'),
                        ),
                        CheckInSettings(
                          minutes: intervalMinutes,
                          onChange: (value) =>
                              setState(() => intervalMinutes = value),
                        ),
                      ],
                      for (final warning in widget.route.warnings)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(warning),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Sketch extends CustomPainter {
  _Sketch(this.route, this.position, this.away);
  final List<MetrePoint> route;
  final MetrePoint? position;
  final bool away;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 60 || size.height < 60) {
      return;
    }
    final points = [...route, ?position];
    final xs = points.map((p) => p.x), ys = points.map((p) => p.y);
    final left = xs.reduce(math.min), right = xs.reduce(math.max);
    final bottom = ys.reduce(math.min), top = ys.reduce(math.max);
    final scale = math.min(
      (size.width - 54) / math.max(12.0, right - left),
      (size.height - 54) / math.max(12.0, top - bottom),
    );
    Offset at(MetrePoint p) => Offset(
      size.width / 2 + (p.x - (left + right) / 2) * scale,
      size.height / 2 - (p.y - (bottom + top) / 2) * scale,
    );
    final line = Paint()
      ..color = _teal
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    for (int i = 1; i < route.length; i++) {
      canvas.drawLine(at(route[i - 1]), at(route[i]), line);
    }
    void label(MetrePoint p, String title, Color color) {
      final centre = at(p);
      canvas.drawCircle(centre, 14, Paint()..color = color);
      final text = TextPainter(
        text: TextSpan(
          text: title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, centre - Offset(text.width / 2, text.height / 2));
      text.dispose();
    }

    label(route.first, 'A', _teal);
    label(route.last, 'B', _blue);
    if (position case final p?) {
      final centre = at(p);
      final atStop =
          (centre - at(route.first)).distance < 18 ||
          (centre - at(route.last)).distance < 18;
      final radius = atStop ? 19.0 : 8.0;
      final marker = Paint()
        ..style = atStop ? PaintingStyle.stroke : PaintingStyle.fill;
      canvas.drawCircle(
        centre,
        radius,
        marker
          ..color = Colors.white
          ..strokeWidth = 8,
      );
      canvas.drawCircle(
        centre,
        radius,
        marker
          ..color = away ? _red : _ink
          ..strokeWidth = 4,
      );
    }
  }

  @override
  bool shouldRepaint(_Sketch oldDelegate) =>
      route != oldDelegate.route ||
      position != oldDelegate.position ||
      away != oldDelegate.away;
}
