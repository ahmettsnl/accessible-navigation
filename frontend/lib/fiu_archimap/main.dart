import '../app_text.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../fiu_pilot/api.dart';
import 'plan.dart';
import 'geometry.dart' as g;

const teal = Color(0xFF00685E);
const navy = Color(0xFF132D3C);
const blue = Color(0xFF284AC1);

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
  const PilotPage({super.key});
  @override
  State<PilotPage> createState() => _PilotPageState();
}

class _PilotPageState extends State<PilotPage> {
  final client = http.Client();
  late final api = PilotApi(client);
  final controller = MapController();
  Map<int, StopPoint> points = {};
  int? start, end;
  String profile = 'standard';
  String? error;
  Journey? journey;
  bool busy = true;
  bool tileError = false;
  bool showPlan = true;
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
    load();
  }

  @override
  void dispose() {
    client.close();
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
      journey = null;
      start = end = null;
      points = {};
      tileError = false;
    });
    try {
      final result = await api.load();
      if (mounted) {
        setState(() => points = result);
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

  void change(VoidCallback action) {
    if (busy) {
      return;
    }
    setState(() {
      journey = null;
      error = null;
      action();
    });
  }

  Future<void> calculate() async {
    if (busy || start == null || end == null || start == end) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
      journey = null;
    });
    try {
      final result = await api.calculate(points, start!, end!, profile);
      if (!mounted) {
        return;
      }
      setState(() => journey = result);
      controller.fitCamera(fit(result.points));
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

  CameraFit fit(Iterable<StopPoint> stops) => CameraFit.coordinates(
    coordinates: stops.map((p) => p.position).toList(),
    padding: const EdgeInsets.all(42),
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
      message: point.label,
      child: Semantics(
        button: true,
        label: point.label,
        selected: selected,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: busy
              ? null
              : () => change(() {
                  if (start == null || end != null) {
                    start = point.id;
                    end = null;
                  } else if (start != point.id) {
                    end = point.id;
                  }
                }),
          child: Center(
            child: Container(
              width: selected ? 32 : 14,
              height: selected ? 32 : 14,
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
            TileLayer(
              urlTemplate: const String.fromEnvironment(
                'TILE_URL',
                defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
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
                    tooltip: showPlan ? 'Hide ArchiMap' : 'Show ArchiMap',
                    icon: Icon(
                      showPlan ? Icons.layers : Icons.layers_outlined,
                      color: showPlan ? teal : navy,
                    ),
                    onPressed: () => setState(() => showPlan = !showPlan),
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
        if (tileError && !(isPilot && showPlan))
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

  Widget picker(bool first) {
    final selected = first ? start : end;
    return InputDecorator(
      isEmpty: selected == null,
      decoration: InputDecoration(
        labelText: first ? AppText.from : AppText.to,
        prefixIcon: Icon(
          first ? Icons.trip_origin : Icons.flag_outlined,
          color: first ? teal : blue,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          isDense: true,
          isExpanded: true,
          value: selected,
          items: [
            for (final p in points.values)
              DropdownMenuItem(
                value: p.id,
                enabled: p.id != (first ? end : start),
                child: Text(p.label, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: busy
              ? null
              : (v) => change(() {
                  if (first) {
                    start = v;
                  } else {
                    end = v;
                  }
                }),
        ),
      ),
    );
  }

  Widget panel() {
    final result = journey;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (isPilot) ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilterChip(
                label: const Text('ArchiMap'),
                selected: showPlan,
                onSelected: (value) => setState(() => showPlan = value),
              ),
              ActionChip(
                avatar: const Icon(Icons.zoom_out_map, size: 18),
                label: const Text('Area · 400 m'),
                onPressed: overview,
              ),
            ],
          ),
          if (showPlan)
            const Padding(
              padding: EdgeInsets.only(top: 5, bottom: 6),
              child: Text(
                'Approximate layout · Select a marked point to plan a route.',
                style: TextStyle(fontSize: 13, color: Color(0xFF405D60)),
              ),
            ),
        ],
        Row(
          children: [
            Expanded(
              child: Text(
                'Plan your route',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: navy,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Clear selection',
              icon: const Icon(Icons.restart_alt),
              onPressed: busy ? null : () => change(() => start = end = null),
            ),
          ],
        ),
        Text(
          '${points.length} outdoor points · Select on the map or from the list.',
        ),
        const SizedBox(height: 16),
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
              icon: const Icon(Icons.swap_vert),
              onPressed: busy
                  ? null
                  : () => change(() {
                      final old = start;
                      start = end;
                      end = old;
                    }),
            ),
          ],
        ),
        const SizedBox(height: 14),
        InputDecorator(
          decoration: const InputDecoration(labelText: AppText.profile),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: profile,
              isExpanded: true,
              isDense: true,
              items: [
                for (final p in profiles.entries)
                  DropdownMenuItem(
                    value: p.key,
                    child: Text(p.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: busy ? null : (p) => change(() => profile = p!),
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: busy || start == null || end == null || start == end
              ? null
              : calculate,
          icon: const Icon(Icons.route_outlined),
          label: Text(busy ? AppText.calculating : AppText.calculate),
        ),
        const SizedBox(height: 14),
        Semantics(
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (error != null)
                Text(error!, style: const TextStyle(color: Color(0xFF962921))),
              if (result != null) ...[
                Text(
                  '${result.metres.toStringAsFixed(1)} m  ·  ${result.points.length - 1} segments',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: navy,
                  ),
                ),
                for (final warning in result.warnings) Text(warning),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Route points'),
                  children: [
                    for (final p in result.points)
                      ListTile(
                        title: Text(p.label),
                        subtitle: Text(
                          '${p.position.latitude.toStringAsFixed(6)}, ${p.position.longitude.toStringAsFixed(6)}',
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: navy,
      foregroundColor: Colors.white,
      title: const Text('FIU Campus Routes', style: TextStyle(fontSize: 18)),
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
                      if (size.maxWidth >= 820) {
                        return Row(
                          children: [
                            SizedBox(width: 380, child: panel()),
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
