import 'dart:async' show Timer;
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:flutter/foundation.dart' show mapEquals;
import '../app_text.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../fiu_pilot/api.dart';
import '../fiu_pilot/campus_location.dart';
import '../fiu_reports/public_api.dart';
import '../fiu_reports/report_api.dart' show ReportError;
import 'directions.dart';
import 'map_views.dart';
import 'weather_panel.dart';
import 'satellite_layer.dart';
import 'plan.dart';
import '../fiu_archimap/geometry.dart' as g;
import 'places.dart';
import '../fiu_pilot/route_preferences.dart';
import 'preference_dialog.dart';

const teal = Color(0xFF006D5F);
const navy = Color(0xFF102E38);
const blue = Color(0xFF304FC7);

void main() => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'FIU Campus Routes',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: teal, primary: teal),
      scaffoldBackgroundColor: Colors.white,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF2F6F6),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    ),
    home: const PilotPage(),
  ),
);

class PilotPage extends StatefulWidget {
  const PilotPage({
    super.key,
    this.transport,
    this.locationReader,
    this.sharedMobility,
    this.onMobilityChanged,
    this.accountProfile,
    this.onReport,
    this.showTiles = true,
    this.showReports = false,
    this.reportRevision = 0,
  });
  final http.Client? transport;
  final LocationReader? locationReader;
  final String? sharedMobility;
  final ValueChanged<String>? onMobilityChanged;
  final String? accountProfile;
  final ValueChanged<int?>? onReport;
  final bool showTiles, showReports;
  final int reportRevision;
  @override
  State<PilotPage> createState() => _PilotPageState();
}

class _PilotPageState extends State<PilotPage> {
  late final client = widget.transport ?? http.Client();
  late final api = PilotApi(client);
  final controller = MapController();
  Map<int, StopPoint> points = {};
  int? start, end;
  String profile = 'standard';
  RoutePreferences preferences = const RoutePreferences();
  int sessionRevision = 0;
  String? error;
  Journey? _journey;
  Journey? get journey => _journey;
  List<CampusLeg> _legs = const [];
  int _legIndex = 0;
  set journey(Journey? value) {
    _journey = value;
    _legs = value == null ? const [] : campusLegs(value);
    _legIndex = 0;
  }

  Widget _guide(Journey current) {
    final leg = _legs[_legIndex];
    final done = _legIndex == _legs.length - 1;
    final symbol = switch (leg.move) {
      CampusMove.start => Icons.explore_outlined,
      CampusMove.left => Icons.turn_left,
      CampusMove.right => Icons.turn_right,
      CampusMove.back => Icons.u_turn_left,
      CampusMove.arrive => Icons.flag_outlined,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          'Directions · ${_legIndex + 1} of ${_legs.length}',
          style: const TextStyle(color: Color(0xffb6efdf)),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(symbol, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  leg.instruction(label(current.points.last)),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'Preview only · No live tracking',
          style: TextStyle(color: Color(0xffc3dede), fontSize: 13),
        ),
        if (_legs.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton(
                  key: const ValueKey('campusPrevious'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    disabledForegroundColor: Colors.white54,
                    side: const BorderSide(color: Colors.white54),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: _legIndex == 0
                      ? null
                      : () => setState(() => _legIndex--),
                  child: const Text('Previous'),
                ),
                FilledButton(
                  key: const ValueKey('campusNext'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xffa1efdb),
                    foregroundColor: const Color(0xff072e33),
                  ),
                  onPressed: () =>
                      setState(() => _legIndex = done ? 0 : _legIndex + 1),
                  child: Text(done ? 'Restart' : 'Next'),
                ),
              ],
            ),
          ),
      ],
    );
  }

  List<RouteOption> choices = const [];
  int routeRevision = 0;
  bool locating = false;
  String? gpsNote;
  CampusFix? _position;
  String? _positionInfo;
  Timer? _positionExpiry;

  void _forgetPosition() {
    _positionExpiry?.cancel();
    _positionExpiry = null;
    _position = null;
    _positionInfo = null;
  }

  void _backToCampus() {
    setState(_forgetPosition);
    if (controllerReady && points.isNotEmpty) {
      controller.fitCamera(fit(points.values));
    }
  }

  void _showReading(CampusFix fix, String message) {
    final point = LatLng(fix.lat, fix.lon);
    final remaining =
        const Duration(minutes: 1) -
        DateTime.now().difference(fix.measuredAt).abs();
    if (remaining <= Duration.zero) {
      throw const LocationProblem('This location is out of date. Try again.');
    }
    setState(() {
      _forgetPosition();
      _position = fix;
      _positionInfo = message;
    });
    _positionExpiry = Timer(remaining, () {
      if (mounted && identical(_position, fix)) {
        _backToCampus();
      }
    });
    if (controllerReady) {
      final zoom = fix.accuracy <= 25
          ? 18.0
          : fix.accuracy <= 100
          ? 16.0
          : fix.accuracy <= 500
          ? 14.0
          : fix.accuracy <= 3000
          ? 11.0
          : 8.0;
      controller.move(point, zoom);
    }
  }

  Widget _readingLayer(CampusFix reading) {
    final point = LatLng(reading.lat, reading.lon);
    return IgnorePointer(
      key: const ValueKey('positionPreview'),
      child: CircleLayer(
        circles: [
          if (reading.accuracy <= 10000)
            CircleMarker(
              point: point,
              radius: reading.accuracy,
              useRadiusInMeter: true,
              color: const Color(0x192563EB),
              borderColor: const Color(0x992563EB),
              borderStrokeWidth: 1.5,
            ),
          CircleMarker(
            point: point,
            radius: 8,
            color: const Color(0xFF1756B4),
            borderColor: Colors.white,
            borderStrokeWidth: 3,
          ),
        ],
      ),
    );
  }

  Widget _readingCard() => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
    decoration: BoxDecoration(
      color: const Color(0xFFEAF2FF),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(_positionInfo!, style: const TextStyle(color: navy)),
        ),
        TextButton.icon(
          key: const ValueKey('backToCampus'),
          onPressed: _backToCampus,
          icon: const Icon(Icons.fit_screen),
          label: const Text('Back to campus'),
        ),
      ],
    ),
  );

  void _clearRoutes() {
    routeRevision++;
    journey = null;
    choices = const [];
  }

  bool busy = true;
  final panelScroll = ScrollController();
  String label(StopPoint point) => isPilot ? pointName(point) : point.label;
  bool tileError = false;
  CampusView _view = CampusView.plan;
  bool get showPlan => _view == CampusView.plan;
  bool get _contrast => isPilot && _view == CampusView.contrast;

  bool get _satellite => isPilot && _view == CampusView.satellite;
  bool get _idleMap =>
      start == null && end == null && journey == null && _position == null;

  void _selectMapView(CampusView next) {
    if (next == _view) return;
    final wasSatellite = _satellite;
    setState(() => _view = next);
    if (!_idleMap || points.isEmpty) return;
    if (_satellite) {
      controller.move(satelliteCentre, satelliteOverviewZoom);
    } else if (wasSatellite && controller.camera.zoom < 17) {
      controller.fitCamera(fit(points.values));
    }
  }

  void _satelliteFailed() {
    if (!mounted || !_satellite) return;
    _selectMapView(CampusView.street);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(
        content: Text('Satellite unavailable. Switched to Street.'),
      ),
    );
  }

  List<PublicObstacle> obstacles = [];
  bool loadingObstacles = false;
  String? obstacleError;
  int obstacleRequest = 0;
  bool get isPilot =>
      api.area == const int.fromEnvironment('AREA_ID', defaultValue: 36) &&
      points.values.every(
        (p) =>
            p.position.latitude >= g.sheet[0].latitude &&
            p.position.latitude <= g.sheet[2].latitude &&
            p.position.longitude >= g.sheet[0].longitude &&
            p.position.longitude <= g.sheet[2].longitude,
      );

  void overview() {
    controller.fitCamera(
      CameraFit.coordinates(
        coordinates: g.sheet,
        padding: const EdgeInsets.all(14),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    if (profiles.containsKey(widget.sharedMobility)) {
      profile = widget.sharedMobility!;
    } else if (profiles.containsKey(widget.accountProfile)) {
      profile = widget.accountProfile!;
    }
    load();
  }

  @override
  void didUpdateWidget(PilotPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.showReports &&
        widget.reportRevision != oldWidget.reportRevision) {
      _clearRoutes();
      if (points.isNotEmpty) {
        refreshObstacles();
      }
    }
    if (widget.accountProfile == oldWidget.accountProfile &&
        widget.sharedMobility != oldWidget.sharedMobility &&
        widget.sharedMobility != profile &&
        profiles.containsKey(widget.sharedMobility)) {
      profile = widget.sharedMobility!;
      if (gpsNote != null) {
        start = null;
        gpsNote = null;
      }
      _forgetPosition();
      _clearRoutes();
      if (points.isNotEmpty) {
        error = null;
      }
    }
    if (widget.accountProfile == oldWidget.accountProfile) {
      return;
    }
    _forgetPosition();
    if (gpsNote != null) {
      start = null;
      gpsNote = null;
    }
    if (widget.accountProfile == null || oldWidget.accountProfile == null) {
      preferences = const RoutePreferences();
      sessionRevision++;
    }
    if (widget.accountProfile == null) {
      profile = 'standard';
    } else if (profiles.containsKey(widget.accountProfile)) {
      profile = widget.accountProfile!;
    }
    _clearRoutes();
    if (points.isNotEmpty) {
      error = null;
    }
  }

  @override
  void dispose() {
    _forgetPosition();
    panelScroll.dispose();
    if (widget.transport == null) {
      client.close();
    }
    controller.dispose();
    super.dispose();
  }

  String explain(Object e) => e is PilotError
      ? e.message
      : 'Unexpected response. Check your connection.';

  Future<void> load() async {
    setState(() {
      busy = true;
      error = null;
      _clearRoutes();
      gpsNote = null;
      _forgetPosition();
      start = end = null;
      points = {};
      obstacles = [];
      obstacleRequest++;
      loadingObstacles = false;
      obstacleError = null;
      tileError = false;
    });
    try {
      final result = await api.load();
      if (mounted) {
        setState(() => points = result);
        if (widget.showReports) {
          refreshObstacles();
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = explain(e));
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> refreshObstacles() async {
    final request = ++obstacleRequest;
    setState(() {
      loadingObstacles = true;
      obstacles = [];
      obstacleError = null;
      _clearRoutes();
    });
    try {
      final result = await PublicReportsApi(api).load(points);
      if (mounted && request == obstacleRequest) {
        setState(() {
          obstacles = result;
          loadingObstacles = false;
        });
      }
    } catch (e) {
      if (mounted && request == obstacleRequest) {
        setState(() {
          loadingObstacles = false;
          obstacleError = e is ReportError
              ? e.message
              : 'Could not load approved obstacles.';
        });
      }
    }
  }

  Future<void> obstacleDetails(List<PublicObstacle> items) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Approved obstacles'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final item in items) ...[
                  Text(
                    '#${item.id} · ${item.label}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(item.impact),
                  if (item.description.isNotEmpty) Text(item.description),
                  Text(
                    item.position == null
                        ? 'Map position unavailable'
                        : 'Approximate location on segment #${item.edge}',
                    style: const TextStyle(color: Color(0xFF4B6369)),
                  ),
                  const Divider(height: 24),
                ],
                const Text(
                  'Reports reflect the last refresh. They do not confirm safe passage.',
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> locateAndRoute() async {
    final destination = end;
    if (busy || points.isEmpty) {
      return;
    }
    if (_position != null) {
      _backToCampus();
    }
    setState(() {
      busy = true;
      locating = true;
      error = null;
      if (destination != null) {
        _clearRoutes();
        if (gpsNote != null) {
          start = null;
        }
        gpsNote = null;
      }
    });
    final revision = routeRevision;
    final requested = profile;
    bool valid() =>
        mounted &&
        revision == routeRevision &&
        profile == requested &&
        destination == end;
    try {
      final fix = await (widget.locationReader ?? readCampusFix)().timeout(
        const Duration(seconds: 30),
        onTimeout: () => throw const LocationProblem(
          'Location timed out. Please try again.',
        ),
      );
      if (!valid()) {
        return;
      }
      fix.validateReading();
      if (fix.lat.abs() > 85.05112878) {
        throw const LocationProblem(
          'Location is outside the map. Select a starting point.',
        );
      }
      final accuracy = 'Estimated accuracy: ±${fix.accuracy.ceil()} m.';
      final nearby = points.values.any(
        (p) =>
            fix.metresTo(p.position.latitude, p.position.longitude) <=
            gpsLimitMetres,
      );
      if (fix.accuracy > gpsLimitMetres) {
        _showReading(
          fix,
          '$accuracy Too imprecise for routing. Try outdoors or select a starting point manually.',
        );
        return;
      }
      if (!nearby) {
        _showReading(
          fix,
          '$accuracy No campus point within $gpsLimitMetres m. Select a starting point manually.',
        );
        return;
      }
      if (destination == null) {
        _showReading(
          fix,
          '$accuracy Blue dot: one location reading. Select a destination, then tap “Route from my location”.',
        );
        return;
      }
      final result = await api.routeFromFix(
        points,
        fix,
        destination,
        requested,
        preferences: preferences,
      );
      if (!valid()) {
        return;
      }
      setState(() {
        start = result.journey.points.first.id;
        journey = result.journey;
        gpsNote =
            'Location accuracy: ±${fix.accuracy.ceil()} m. '
            'Route starts ${result.gap.toStringAsFixed(1)} m from the measured position. '
            'This gap is not routed or verified.';
      });
      controller.fitCamera(fit(result.journey.points));
    } catch (e) {
      if (valid()) {
        setState(() => error = e is LocationProblem ? e.message : explain(e));
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          locating = false;
        });
        if (valid() && panelScroll.hasClients) {
          panelScroll.jumpTo(0);
        }
      }
    }
  }

  void change(VoidCallback action) {
    if (!busy && _position != null) {
      _backToCampus();
    }
    if (busy) {
      return;
    }
    setState(() {
      _clearRoutes();
      error = null;
      final previousStart = start;
      action();
      if (start != previousStart) {
        gpsNote = null;
      }
    });
  }

  Future<void> editPreferences() async {
    if (busy) {
      return;
    }
    final session = sessionRevision;
    final next = await showDialog<RoutePreferences>(
      context: context,
      builder: (_) => PreferenceDialog(initial: preferences),
    );
    if (!mounted ||
        next == null ||
        session != sessionRevision ||
        mapEquals(next.toJson(), preferences.toJson())) {
      return;
    }
    change(() => preferences = next);
  }

  Future<void> calculate({bool compare = false}) async {
    if (busy || start == null || end == null || start == end) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
      _clearRoutes();
    });
    final token = routeRevision;
    final requested = profile;
    final session = sessionRevision;
    final revision = widget.reportRevision;
    final request = obstacleRequest;
    try {
      final results = compare
          ? await api.alternatives(
              points,
              start!,
              end!,
              requested,
              preferences: preferences,
            )
          : [
              RouteOption(
                'recommended',
                await api.calculate(
                  points,
                  start!,
                  end!,
                  requested,
                  preferences: preferences,
                ),
              ),
            ];
      if (!mounted ||
          token != routeRevision ||
          session != sessionRevision ||
          requested != profile ||
          revision != widget.reportRevision ||
          request != obstacleRequest) {
        return;
      }
      setState(() {
        choices = compare ? results : const [];
        journey = results.first.journey;
      });
      controller.fitCamera(fit(results.first.journey.points));
    } catch (e) {
      if (mounted &&
          token == routeRevision &&
          session == sessionRevision &&
          requested == profile &&
          revision == widget.reportRevision &&
          request == obstacleRequest) {
        setState(() => error = explain(e));
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && panelScroll.hasClients) {
            panelScroll.animateTo(
              0,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
            );
          }
        });
      }
    }
  }

  Widget comparePanel(Journey current) {
    if (choices.isEmpty) {
      return OutlinedButton.icon(
        key: const ValueKey('compareRoutes'),
        onPressed: busy ? null : () => calculate(compare: true),
        icon: const Icon(Icons.alt_route),
        label: const Text('Compare routes'),
      );
    }
    if (choices.length == 1) {
      return const Text(
        'Only one suitable route was found with these settings.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Route options',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        const Text(
          'Recommended uses your profile and preferences. Shorter paths may have higher costs.',
        ),
        const SizedBox(height: 6),
        for (final option in choices)
          Semantics(
            selected: identical(option.journey, current),
            child: ListTile(
              key: ValueKey('choice-${option.kind}'),
              contentPadding: const EdgeInsets.symmetric(horizontal: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              selected: identical(option.journey, current),
              selectedColor: teal,
              selectedTileColor: const Color(0xFFE6F5F1),
              leading: Icon(
                identical(option.journey, current)
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
              ),
              title: Text(option.label),
              subtitle: Text(
                '${option.journey.metres.toStringAsFixed(1)} m · '
                '${option.journey.points.length - 1} segments'
                '${option.journey.warnings.isEmpty ? "" : " · Warnings"}',
              ),
              onTap: busy
                  ? null
                  : () {
                      setState(() => journey = option.journey);
                      controller.fitCamera(fit(option.journey.points));
                    },
            ),
          ),
      ],
    );
  }

  CameraFit fit(Iterable<StopPoint> stops) => CameraFit.coordinates(
    coordinates: stops.map((p) => p.position).toList(),
    padding: const EdgeInsets.fromLTRB(42, 72, 42, 44),
    maxZoom: 20,
  );

  Widget marker(StopPoint point) {
    final first = point.id == start, last = point.id == end;
    final selected = first || last;
    final color = first
        ? teal
        : last
        ? blue
        : navy;
    return Tooltip(
      message: label(point),
      child: Semantics(
        button: true,
        label: label(point),
        selected: selected,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: busy
              ? null
              : () => change(() {
                  if (start == null && end != null) {
                    if (end != point.id) {
                      start = point.id;
                    }
                  } else if (start == null || end != null) {
                    start = point.id;
                    end = null;
                  } else if (start != point.id) {
                    end = point.id;
                  }
                }),
          child: Center(
            child: Container(
              width: selected ? 34 : 14,
              height: selected ? 34 : 14,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 4),
                ],
              ),
              child: selected
                  ? Text(
                      first ? 'A' : 'B',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }

  Widget map(bool showZoom) {
    final campusMarkers = MarkerLayer(
      markers: [
        for (final p in [
          ...points.values.where((p) => p.id != start && p.id != end),
          if (start != null) points[start]!,
          if (end != null) points[end]!,
        ])
          Marker(point: p.position, width: 44, height: 44, child: marker(p)),
      ],
    );
    final path = journey?.points.map((p) => p.position).toList();
    return Stack(
      fit: StackFit.expand,
      children: [
        FlutterMap(
          key: const ValueKey('campusMap'),
          mapController: controller,
          options: MapOptions(
            initialCameraFit: fit(points.values),
            maxZoom: 21,
          ),
          children: [
            if (widget.showTiles && _satellite)
              SatelliteTiles(onUnavailable: _satelliteFailed)
            else if (widget.showTiles && !_contrast)
              TileLayer(
                urlTemplate: const String.fromEnvironment(
                  'TILE_URL',
                  defaultValue:
                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                ),
                userAgentPackageName: 'com.ahmetsenel.fiu.accessiblenavigation',
                maxNativeZoom: 19,
                maxZoom: 21,
                errorTileCallback: (tile, exception, stack) {
                  if (tileError) {
                    return;
                  }
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && !tileError) {
                      setState(() => tileError = true);
                    }
                  });
                },
              ),
            if (_contrast) const ContrastPlan(),
            if (_satellite) const SatelliteOutline(),
            if (isPilot && showPlan) const CampusPlan(),
            if (path != null)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: path,
                    strokeWidth: 6,
                    color: blue,
                    borderStrokeWidth: 2,
                    borderColor: Colors.white,
                  ),
                  if (_legs.isNotEmpty && _legs[_legIndex].path.length > 1)
                    Polyline(
                      points: _legs[_legIndex].path,
                      strokeWidth: 8,
                      color: const Color(0xff007568),
                      borderStrokeWidth: 2,
                      borderColor: Colors.white,
                    ),
                ],
              ),
            if (_satellite && _idleMap)
              SatellitePoints(
                focus: () => _selectMapView(CampusView.plan),
                points: campusMarkers,
              )
            else
              campusMarkers,
            if (_position case final reading?) _readingLayer(reading),
            if (obstacles.any((o) => o.position != null))
              MarkerLayer(
                markers: [
                  for (final o in obstacles.where((o) => o.position != null))
                    Marker(
                      point: o.position!,
                      width: 38,
                      height: 38,
                      child: Material(
                        color: const Color(0xFF9A351B),
                        shape: const CircleBorder(),
                        elevation: 2,
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          tooltip: 'Approved obstacle #${o.id}: ${o.label}',
                          onPressed: () => obstacleDetails([o]),
                          icon: const Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.white,
                            size: 25,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
        if (isPilot)
          Positioned(
            top: 10,
            left: 10,
            child: Material(
              color: Colors.white,
              elevation: 2,
              borderRadius: BorderRadius.circular(14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: const ValueKey('mapViews'),
                    tooltip: 'Map view',
                    icon: Icon(_view.icon),
                    onPressed: () async {
                      final next = await chooseView(
                        context,
                        _view,
                        profile: profile,
                      );
                      if (mounted && next != null) {
                        _selectMapView(next);
                      }
                    },
                  ),
                  TextButton(
                    onPressed: () => _selectMapView(
                      _view == CampusView.plan
                          ? CampusView.street
                          : CampusView.plan,
                    ),
                    child: Text(_view.title, textScaler: TextScaler.noScaling),
                  ),
                  IconButton(
                    tooltip: _satellite
                        ? 'Satellite overview'
                        : 'Show 400 × 400 m area',
                    icon: const Icon(Icons.zoom_out_map),
                    onPressed: _satellite
                        ? () {
                            controller.move(
                              satelliteCentre,
                              satelliteOverviewZoom,
                            );
                          }
                        : overview,
                  ),
                ],
              ),
            ),
          ),
        Positioned(
          top: 10,
          right: 10,
          child: Material(
            color: Colors.white,
            elevation: 3,
            shadowColor: const Color(0x66102E38),
            borderRadius: BorderRadius.circular(15),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Show all points',
                  icon: const Icon(Icons.fit_screen),
                  onPressed: () => controller.fitCamera(fit(points.values)),
                ),
                if (showZoom) ...[
                  const SizedBox(width: 30, child: Divider(height: 1)),
                  for (final delta in [1, -1])
                    IconButton(
                      tooltip: delta == 1 ? 'Zoom in' : 'Zoom out',
                      onPressed: () {
                        final camera = controller.camera;
                        controller.move(
                          camera.center,
                          (camera.zoom + delta).clamp(1.0, 21.0).toDouble(),
                        );
                      },
                      icon: Icon(delta == 1 ? Icons.add : Icons.remove),
                    ),
                ],
              ],
            ),
          ),
        ),
        if (focusMap)
          Positioned(
            left: 12,
            bottom: 30,
            child: FilledButton.icon(
              key: const ValueKey('backToPlan'),
              style: FilledButton.styleFrom(
                backgroundColor: navy,
                foregroundColor: Colors.white,
              ),
              onPressed: busy ? null : toggleMap,
              icon: const Icon(Icons.tune_rounded),
              label: const Text('Planner'),
            ),
          ),
        if (tileError && !_contrast && !_satellite)
          const Positioned(
            top: 66,
            left: 12,
            right: 72,
            child: ColoredBox(
              color: Colors.white,
              child: Padding(
                padding: EdgeInsets.all(8),
                child: Text('Some map tiles could not be loaded.'),
              ),
            ),
          ),
        if (_satellite)
          const Positioned(
            bottom: 0,
            right: 0,
            left: 0,
            child: Align(
              alignment: Alignment.bottomRight,
              child: SatelliteCredit(),
            ),
          )
        else
          Positioned(
            bottom: 0,
            right: 0,
            child: Material(
              color: Colors.white,
              child: InkWell(
                onTap: _contrast
                    ? null
                    : () async {
                        await launchUrl(
                          Uri.parse('https://www.openstreetmap.org/copyright'),
                        );
                      },
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Text(
                    _contrast
                        ? "archiMap · FIU plan"
                        : isPilot && showPlan
                        ? 'archiMap · © OpenStreetMap contributors'
                        : '© OpenStreetMap contributors',
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> choose(bool first) async {
    if (busy) {
      return;
    }
    var query = '';
    final other = first ? end : start;
    final options = points.values.where((p) => p.id != other).toList()
      ..sort((a, b) => label(a).compareTo(label(b)));
    final chosen = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          final items = options
              .where((p) => matchesCampusPlace(label(p), p.id, query))
              .toList();
          return Dialog(
            insetPadding: const EdgeInsets.all(14),
            backgroundColor: Colors.white,
            child: SizedBox(
              width: 440,
              height: 515,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            first
                                ? 'Choose a starting point'
                                : 'Choose a destination',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 20,
                              color: navy,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    TextField(
                      autofocus: true,
                      onChanged: (v) => update(() => query = searchable(v)),
                      decoration: const InputDecoration(
                        hintText: 'Name or point number',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: items.isEmpty
                          ? const Center(child: Text('No matching points.'))
                          : ListView.builder(
                              itemCount: items.length,
                              itemBuilder: (_, i) {
                                final p = items[i];
                                return ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  title: Text(label(p)),
                                  leading: Icon(campusPlaceIcon(label(p))),
                                  trailing: Text('#${p.id}'),
                                  selected: p.id == (first ? start : end),
                                  onTap: () => Navigator.pop(ctx, p.id),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (!mounted || chosen == null) {
      return;
    }
    change(() {
      if (first) {
        start = chosen;
      } else {
        end = chosen;
      }
    });
    if (start != null && end != null) {
      controller.fitCamera(fit([points[start]!, points[end]!]));
    } else {
      controller.move(points[chosen]!.position, 19);
    }
  }

  Widget picker(bool first) {
    final id = first ? start : end;
    final title = first ? AppText.from : AppText.to;
    return InkWell(
      key: ValueKey(first ? 'from' : 'to'),
      borderRadius: BorderRadius.circular(14),
      onTap: busy ? null : () => choose(first),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: first ? teal : blue,
                shape: BoxShape.circle,
              ),
              child: ExcludeSemantics(
                child: FittedBox(
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Text(
                      first ? 'A' : 'B',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (id != null)
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF476269),
                      ),
                    ),
                  Text(
                    id == null ? title : label(points[id]!),
                    style: TextStyle(
                      fontSize: 15,
                      color: id == null ? const Color(0xFF425C65) : navy,
                      fontWeight: id == null
                          ? FontWeight.w500
                          : FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.expand_more_rounded,
              size: 20,
              color: Color(0xFF48666C),
            ),
          ],
        ),
      ),
    );
  }

  Widget routeFields() => Material(
    color: const Color(0xFFF5F9F9),
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: Color(0xFFD6E2E1)),
      borderRadius: BorderRadius.circular(18),
    ),
    clipBehavior: Clip.antiAlias,
    child: Row(
      children: [
        Expanded(
          child: Column(
            children: [
              picker(true),
              const Divider(height: 1, indent: 51, color: Color(0xFFD8E4E4)),
              picker(false),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 5),
          child: IconButton(
            tooltip: AppText.reverse,
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: teal,
              side: const BorderSide(color: Color(0xFFD7E3E3)),
            ),
            onPressed: busy || (start == null && end == null)
                ? null
                : () => change(() {
                    final old = start;
                    start = end;
                    end = old;
                  }),
            icon: const Icon(Icons.swap_vert_rounded),
          ),
        ),
      ],
    ),
  );

  Widget profileChoice(String value) {
    final active = profile == value;
    const icons = {
      'standard': Icons.directions_walk_rounded,
      'wheelchair': Icons.accessible_forward,
      'crutches': Icons.accessibility_new_rounded,
      'limited_mobility': Icons.elderly,
    };
    return Semantics(
      selected: active,
      child: OutlinedButton(
        key: ValueKey(value),
        onPressed: busy
            ? null
            : () {
                if (!active) {
                  change(() => profile = value);
                  widget.onMobilityChanged?.call(value);
                }
              },
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 56),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          backgroundColor: active ? const Color(0xFFE3F6EF) : Colors.white,
          foregroundColor: active ? const Color(0xFF005C50) : navy,
          side: BorderSide(
            color: active ? teal : const Color(0xFFCFDDDE),
            width: active ? 2 : 1,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Row(
          children: [
            Icon(icons[value], size: 22),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                profiles[value]!,
                textAlign: TextAlign.left,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
            if (active) const Icon(Icons.check_circle, size: 17),
          ],
        ),
      ),
    );
  }

  Widget routeAction() => FilledButton(
    key: const ValueKey('calculate'),
    style: FilledButton.styleFrom(
      minimumSize: const Size(0, 54),
      backgroundColor: teal,
      foregroundColor: Colors.white,
      disabledBackgroundColor: const Color(0xFFE3EAE9),
      disabledForegroundColor: const Color(0xFF506467),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    ),
    onPressed: busy || start == null || end == null || start == end
        ? null
        : () => calculate(),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy)
          const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else
          const Icon(Icons.route_outlined),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            locating
                ? 'Locating…'
                : busy
                ? AppText.calculating
                : AppText.calculate,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
        ),
      ],
    ),
  );

  Widget planner() => LayoutBuilder(
    builder: (context, box) {
      final pinned =
          box.maxHeight >= 335 &&
          MediaQuery.textScalerOf(context).scale(16) <= 22;
      return Material(
        key: const ValueKey('plannerSurface'),
        color: Colors.white,
        elevation: 6,
        shadowColor: const Color(0x33102E38),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: panel(pinned)),
            if (pinned)
              DecoratedBox(
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: Color(0xFFE0E9E9))),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                  child: routeAction(),
                ),
              ),
          ],
        ),
      );
    },
  );

  Widget panel(bool pinned) {
    final result = journey;
    return SingleChildScrollView(
      controller: panelScroll,
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Plan your route',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: navy,
                    letterSpacing: -0.8,
                  ),
                ),
              ),
              IconButton(
                tooltip: AppText.reset,
                icon: const Icon(Icons.restart_alt),
                onPressed: busy || (start == null && end == null)
                    ? null
                    : () => change(() => start = end = null),
              ),
            ],
          ),
          if (_positionInfo != null) _readingCard(),
          if (result != null || error != null)
            Semantics(
              liveRegion: true,
              child: Container(
                margin: const EdgeInsets.only(bottom: 12, top: 6),
                decoration: BoxDecoration(
                  gradient: result == null
                      ? null
                      : const LinearGradient(
                          colors: [Color(0xFF10333E), Color(0xFF0C504F)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                  color: result == null ? const Color(0xFFFFF0E9) : null,
                  borderRadius: BorderRadius.circular(18),
                ),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                child: result == null
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            color: Color(0xFF8A3011),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              error!,
                              style: const TextStyle(color: Color(0xFF8A3011)),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.route_rounded,
                                color: Color(0xFF96EACE),
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  choices.isEmpty
                                      ? 'Route preview'
                                      : choices
                                            .firstWhere(
                                              (choice) => identical(
                                                choice.journey,
                                                result,
                                              ),
                                              orElse: () => choices.first,
                                            )
                                            .label,
                                  style: const TextStyle(
                                    color: Color(0xFFC2F8E5),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${result.metres.toStringAsFixed(1)} m',
                            style: const TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            '${profiles[profile]} · ${result.points.length - 1} segments',
                            style: const TextStyle(color: Color(0xFFD2EDE8)),
                          ),
                          for (final warning in result.warnings)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                warning,
                                style: const TextStyle(
                                  color: Color(0xFFFFD798),
                                ),
                              ),
                            ),
                          const SizedBox(height: 12),
                          if (_legs.isNotEmpty) _guide(result),
                          const SizedBox(height: 8),
                          const Divider(color: Color(0x447DE5C5), height: 1),
                          ExpansionTile(
                            iconColor: Colors.white,
                            collapsedIconColor: Colors.white,
                            tilePadding: EdgeInsets.zero,
                            title: const Text(
                              'Route points',
                              style: TextStyle(color: Colors.white),
                            ),
                            children: [
                              for (final p in result.points)
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    label(p),
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                  subtitle: Text(
                                    '#${p.id} · ${p.position.latitude.toStringAsFixed(6)}, ${p.position.longitude.toStringAsFixed(6)}',
                                    style: const TextStyle(
                                      color: Color(0xFFC8EAE5),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
              ),
            ),
          if (result != null && gpsNote != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Semantics(
                liveRegion: true,
                child: Text(gpsNote!, style: const TextStyle(color: navy)),
              ),
            ),
          if (result != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: comparePanel(result),
            ),
          if (result == null && error == null)
            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Text(
                '${points.length} points · Select on the map or search by name.',
                style: const TextStyle(color: Color(0xFF4B6369)),
              ),
            ),
          routeFields(),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const ValueKey('routeFromLocation'),
            onPressed: busy ? null : locateAndRoute,
            icon: const Icon(Icons.my_location),
            label: Text(
              locating
                  ? 'Finding location…'
                  : end == null
                  ? 'Show my location'
                  : 'Route from my location',
            ),
          ),
          Text(
            end == null
                ? 'One reading for the map only. Map tiles may reveal the area you view.'
                : 'Takes a new reading. Only precise, nearby coordinates are sent to the route server.',
            style: const TextStyle(fontSize: 13, color: Color(0xFF425F64)),
          ),
          const SizedBox(height: 18),
          const Text(
            AppText.profile,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 17,
              color: navy,
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (_, size) {
              final single =
                  size.maxWidth < 300 ||
                  MediaQuery.textScalerOf(context).scale(14) > 20;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final key in profiles.keys)
                    SizedBox(
                      width: single ? size.maxWidth : (size.maxWidth - 10) / 2,
                      child: profileChoice(key),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          Material(
            color: preferences.summary.isEmpty
                ? const Color(0xFFF2F6F6)
                : const Color(0xFFE6F6F1),
            borderRadius: BorderRadius.circular(14),
            child: ListTile(
              key: const ValueKey('routePreferences'),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              leading: const Icon(Icons.tune, color: teal),
              title: const Text(
                'Route preferences',
                style: TextStyle(fontWeight: FontWeight.w600, color: navy),
              ),
              subtitle: Text(
                preferences.summary.isEmpty
                    ? 'Profile defaults'
                    : preferences.summary,
                style: const TextStyle(color: Color(0xFF425F64)),
              ),
              trailing: const Icon(Icons.chevron_right, color: teal),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 4,
              ),
              enabled: !busy,
              onTap: busy ? null : editPreferences,
            ),
          ),
          const SizedBox(height: 14),
          if (isPilot)
            TextButton.icon(
              key: const ValueKey('buildingAccess'),
              icon: const Icon(Icons.accessible),
              label: const Text('FIU building access · Not verified'),
              onPressed: () => showFiuAccess(context, profile: profile),
            ),
          if (!pinned) routeAction(),
          if (widget.showReports) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    loadingObstacles
                        ? 'Loading approved obstacles…'
                        : obstacleError != null
                        ? 'Obstacle data unavailable'
                        : '${obstacles.length} approved obstacles',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh approved obstacles',
                  onPressed: busy || loadingObstacles ? null : refreshObstacles,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            if (loadingObstacles) const LinearProgressIndicator(),
            if (obstacleError != null)
              Text(
                obstacleError!,
                style: const TextStyle(color: Color(0xFF8A3011)),
              ),
            if (obstacles.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => obstacleDetails(obstacles),
                icon: const Icon(Icons.warning_amber_rounded),
                label: const Text('View approved obstacles'),
              ),
          ],
          if (widget.onReport != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: busy ? null : () => widget.onReport!(start),
              icon: const Icon(Icons.report_outlined),
              label: Text(
                start == null ? AppText.report : 'Report near starting point',
              ),
            ),
          ],
          if (isPilot && (showPlan || _contrast))
            const Padding(
              padding: EdgeInsets.only(top: 18),
              child: Text(
                'ArchiMap · Approximate campus layout. Point names describe map positions.',
                style: TextStyle(fontSize: 13, color: Color(0xFF4B6369)),
              ),
            ),
        ],
      ),
    );
  }

  Size? _lastMapSize;
  bool focusMap = false;

  void toggleMap() {
    setState(() => focusMap = !focusMap);
  }

  void _fitAfterResize() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || points.isEmpty || !controllerReady) {
        return;
      }
      final current = journey;
      if (current != null) {
        controller.fitCamera(fit(current.points));
      } else if (start != null && end != null) {
        controller.fitCamera(fit([points[start]!, points[end]!]));
      } else if (start != null || end != null) {
        controller.move(points[(start ?? end)!]!.position, 19);
      } else {
        controller.fitCamera(fit(points.values));
      }
    });
  }

  bool get controllerReady => mapSurfaceKey.currentContext != null;
  final mapSurfaceKey = GlobalKey();

  Widget workspace(BuildContext context, BoxConstraints size) {
    final wide =
        size.maxWidth >= 800 || (size.maxWidth >= 600 && size.maxHeight < 420);
    final width = wide
        ? (size.maxWidth * .34).clamp(316.0, 428.0).toDouble()
        : size.maxWidth;
    final mapHeight = wide || focusMap
        ? size.maxHeight
        : (size.maxHeight * .41)
              .clamp(148.0, double.infinity)
              .clamp(0.0, size.maxHeight * .65)
              .toDouble();
    final mapWidth = size.maxWidth - (wide && !focusMap ? width : 0.0);
    final nextSize = Size(mapWidth, mapHeight);
    final previousSize = _lastMapSize;
    if (mapWidth >= 160 &&
        mapHeight >= 140 &&
        MediaQuery.viewInsetsOf(context).bottom == 0) {
      _lastMapSize = nextSize;
      if (previousSize != null && previousSize != nextSize) {
        _fitAfterResize();
      }
    }
    return Stack(
      children: [
        Positioned(
          left: wide && !focusMap ? width : 0,
          top: 0,
          right: 0,
          height: mapHeight,
          child: ColoredBox(
            key: mapSurfaceKey,
            color: const Color(0xFFE8F2EE),
            child: map(mapHeight >= 255),
          ),
        ),
        if (!focusMap)
          Positioned(
            left: 0,
            top: wide ? 0 : mapHeight,
            bottom: 0,
            width: width,
            child: planner(),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: navy,
      foregroundColor: Colors.white,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 0,
      leading: const Icon(
        Icons.explore_rounded,
        color: Color(0xFF8FE5C7),
        size: 32,
      ),
      title: const Text(
        'FIU Campus',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
      ),
      actions: [
        if (points.isNotEmpty && isPilot)
          WeatherButton(key: const ValueKey('campusWeather'), profile: profile),
        if (points.isNotEmpty)
          IconButton(
            key: const ValueKey('expandCampusMap'),
            tooltip: focusMap ? 'Show route planner' : 'Expand map',
            icon: Icon(
              focusMap
                  ? Icons.close_fullscreen_rounded
                  : Icons.open_in_full_rounded,
            ),
            onPressed: busy ? null : toggleMap,
          ),
        IconButton(
          tooltip: 'Refresh data',
          onPressed: busy ? null : load,
          icon: const Icon(Icons.refresh),
        ),
        const SizedBox(width: 6),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            color: const Color(0xFFFFF4DA),
            child: const Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: Color(0xFF7D4F00),
                  size: 18,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppText.campusWarning,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      color: Color(0xFF664000),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: points.isEmpty
                ? Center(
                    child: busy
                        ? const SingleChildScrollView(
                            padding: EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircularProgressIndicator(),
                                SizedBox(height: 16),
                                Text(
                                  'Connecting to the campus server…',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                                SizedBox(height: 8),
                                Text(
                                  'The server may need a moment to start. Please wait.',
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          )
                        : SingleChildScrollView(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.cloud_off_outlined,
                                  size: 36,
                                  color: teal,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  error ?? 'No data',
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 16),
                                FilledButton(
                                  onPressed: load,
                                  child: const Text(AppText.tryAgain),
                                ),
                              ],
                            ),
                          ),
                  )
                : LayoutBuilder(builder: workspace),
          ),
        ],
      ),
    ),
  );
}
