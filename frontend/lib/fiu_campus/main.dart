import 'package:flutter/foundation.dart' show mapEquals;
import '../app_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../fiu_pilot/api.dart';
import '../fiu_pilot/campus_location.dart';
import '../fiu_reports/public_api.dart';
import '../fiu_reports/report_api.dart' show ReportError;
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
    this.accountProfile,
    this.onReport,
    this.showTiles = true,
    this.showReports = false,
    this.reportRevision = 0,
  });
  final http.Client? transport;
  final LocationReader? locationReader;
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
  Journey? journey;
  List<RouteOption> choices = const [];
  int routeRevision = 0;
  bool locating = false;
  String? gpsNote;

  void _clearRoutes() {
    routeRevision++;
    journey = null;
    choices = const [];
  }

  bool busy = true;
  final panelScroll = ScrollController();
  String label(StopPoint point) => isPilot ? pointName(point) : point.label;
  bool tileError = false;
  bool showPlan = true;
  List<PublicObstacle> obstacles = [];
  bool loadingObstacles = false;
  String? obstacleError;
  int obstacleRequest = 0;
  bool get isPilot =>
      api.area == 36 &&
      points.values.every(
        (p) =>
            p.position.latitude >= g.sheet[0].latitude &&
            p.position.latitude <= g.sheet[2].latitude &&
            p.position.longitude >= g.sheet[0].longitude &&
            p.position.longitude <= g.sheet[2].longitude,
      );

  void overview() {
    setState(() => showPlan = true);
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
    if (profiles.containsKey(widget.accountProfile)) {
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
    if (widget.accountProfile == oldWidget.accountProfile) {
      return;
    }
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
    if (busy || destination == null) {
      return;
    }
    setState(() {
      busy = true;
      locating = true;
      error = null;
      _clearRoutes();
      gpsNote = null;
      start = null;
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

  Widget map() {
    final path = journey?.points.map((p) => p.position).toList();
    return Stack(
      fit: StackFit.expand,
      children: [
        FlutterMap(
          mapController: controller,
          options: MapOptions(
            initialCameraFit: fit(points.values),
            maxZoom: 21,
          ),
          children: [
            if (widget.showTiles)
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
                ],
              ),
            MarkerLayer(
              markers: [
                for (final p in [
                  ...points.values.where((p) => p.id != start && p.id != end),
                  if (start != null) points[start]!,
                  if (end != null) points[end]!,
                ])
                  Marker(
                    point: p.position,
                    width: 36,
                    height: 36,
                    child: marker(p),
                  ),
              ],
            ),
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
                  Semantics(
                    toggled: showPlan,
                    child: TextButton.icon(
                      onPressed: () => setState(() => showPlan = !showPlan),
                      icon: Icon(
                        showPlan ? Icons.layers : Icons.layers_outlined,
                        size: 19,
                      ),
                      label: const Text('ArchiMap'),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Show 400 × 400 m area',
                    icon: const Icon(Icons.zoom_out_map),
                    onPressed: overview,
                  ),
                ],
              ),
            ),
          ),
        Positioned(
          top: 12,
          right: 12,
          child: Material(
            color: Colors.white,
            elevation: 2,
            borderRadius: BorderRadius.circular(16),
            child: IconButton(
              tooltip: 'Show all points',
              icon: const Icon(Icons.fit_screen),
              onPressed: () => controller.fitCamera(fit(points.values)),
            ),
          ),
        ),
        if (tileError)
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
        Positioned(
          bottom: 0,
          right: 0,
          child: Material(
            color: Colors.white,
            child: InkWell(
              onTap: () async {
                await launchUrl(
                  Uri.parse('https://www.openstreetmap.org/copyright'),
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: Text(
                  isPilot && showPlan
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
              .where(
                (p) => searchable(
                  '${label(p)} ${localName(label(p))} #${p.id}',
                ).contains(query),
              )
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
    return Material(
      color: const Color(0xFFF2F6F6),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: ValueKey(first ? 'from' : 'to'),
        borderRadius: BorderRadius.circular(14),
        onTap: busy ? null : () => choose(first),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          child: Row(
            children: [
              Icon(
                first ? Icons.trip_origin : Icons.flag_rounded,
                color: first ? teal : blue,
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
                          color: Color(0xFF4D676B),
                          fontSize: 12,
                        ),
                      ),
                    Text(
                      id == null ? title : label(points[id]!),
                      style: TextStyle(
                        color: navy,
                        fontSize: 16,
                        fontWeight: id == null
                            ? FontWeight.w500
                            : FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.expand_more, color: Color(0xFF506A6E), size: 20),
            ],
          ),
        ),
      ),
    );
  }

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
                if (profile != value) {
                  change(() => profile = value);
                }
              },
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 76),
          foregroundColor: active ? teal : navy,
          backgroundColor: active ? const Color(0xFFE6F6F1) : Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          side: BorderSide(
            color: active ? teal : const Color(0xFFCFDDDE),
            width: active ? 1.8 : 1,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icons[value], size: 24),
                const Spacer(),
                if (active) const Icon(Icons.check_circle, size: 18),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              profiles[value]!,
              textAlign: TextAlign.left,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }

  Widget panel() {
    final result = journey;
    return SingleChildScrollView(
      controller: panelScroll,
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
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
          if (result != null || error != null)
            Semantics(
              liveRegion: true,
              child: Container(
                margin: const EdgeInsets.only(bottom: 16, top: 6),
                decoration: BoxDecoration(
                  color: result != null ? navy : const Color(0xFFFFEFE5),
                  borderRadius: BorderRadius.circular(16),
                ),
                padding: const EdgeInsets.all(16),
                child: result == null
                    ? Text(
                        error!,
                        style: const TextStyle(color: Color(0xFF8A3011)),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${result.metres.toStringAsFixed(1)} m',
                            style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            '${profiles[profile]} · ${result.points.length - 1} segments',
                            style: const TextStyle(color: Color(0xFFC8EAE5)),
                          ),
                          for (final w in result.warnings)
                            Text(
                              w,
                              style: const TextStyle(color: Color(0xFFFFD798)),
                            ),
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
          Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    picker(true),
                    const SizedBox(height: 10),
                    picker(false),
                  ],
                ),
              ),
              IconButton(
                tooltip: AppText.reverse,
                icon: const Icon(Icons.swap_vert_rounded),
                onPressed: busy || (start == null && end == null)
                    ? null
                    : () => change(() {
                        final old = start;
                        start = end;
                        end = old;
                      }),
              ),
            ],
          ),
          const SizedBox(height: 22),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('routeFromLocation'),
            onPressed: busy || end == null ? null : locateAndRoute,
            icon: const Icon(Icons.my_location),
            label: Text(
              locating ? 'Finding location…' : 'Route from my location',
            ),
          ),
          Text(
            end == null
                ? 'Select a destination to use your location.'
                : 'Uses one location reading. Near campus, your coordinates are sent to the route server.',
            style: const TextStyle(fontSize: 13, color: Color(0xFF425F64)),
          ),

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
                  size.maxWidth < 276 ||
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
          FilledButton.icon(
            key: const ValueKey('calculate'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 54),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: busy || start == null || end == null || start == end
                ? null
                : () => calculate(),
            icon: const Icon(Icons.route_outlined),
            label: Text(
              locating
                  ? 'Locating…'
                  : (busy ? AppText.calculating : AppText.calculate),
              style: const TextStyle(fontSize: 16),
            ),
          ),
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
          if (isPilot && showPlan)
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: navy,
      foregroundColor: Colors.white,
      leading: const Icon(
        Icons.explore_rounded,
        color: Color(0xFF8FE5C7),
        size: 32,
      ),
      titleSpacing: 0,
      title: const Text(
        'FIU Campus',
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      ),
      actions: [
        IconButton(
          tooltip: 'Refresh data',
          onPressed: busy ? null : load,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            color: const Color(0xFFFFF1D1),
            child: const Text(
              AppText.campusWarning,
              style: TextStyle(color: Color(0xFF684000)),
            ),
          ),
          Expanded(
            child: points.isEmpty
                ? Center(
                    child: busy
                        ? const CircularProgressIndicator()
                        : SingleChildScrollView(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              children: [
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
                : LayoutBuilder(
                    builder: (context, size) {
                      if (size.maxWidth >= 820 ||
                          (size.maxWidth >= 580 && size.maxHeight < 380)) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              width: size.maxWidth >= 820 ? 410 : 310,
                              child: panel(),
                            ),
                            Expanded(child: map()),
                          ],
                        );
                      }
                      return Column(
                        children: [
                          Expanded(flex: 4, child: map()),
                          Expanded(flex: 6, child: panel()),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    ),
  );
}
