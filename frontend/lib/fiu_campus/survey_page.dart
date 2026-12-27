import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'mobility_check.dart';
import 'mobility_samples.dart';
import 'survey_data.dart' as data;
import 'survey_paths.dart';

/// Local inspection only. No selection here changes the route or account.
class SurveyPage extends StatefulWidget {
  const SurveyPage({
    super.key,
    this.showTiles = true,
    this.profile = 'wheelchair',
  });
  final bool showTiles;
  final String profile;
  @override
  State<SurveyPage> createState() => _SurveyPageState();
}

class _SurveyPageState extends State<SurveyPage> {
  static const ink = Color(0xff103440);
  static const teal = Color(0xff006b61);
  static const amber = Color(0xff995506);
  static const red = Color(0xffac3540);
  static const blue = Color(0xff324fbe);
  final LayerHitNotifier<String> hits = ValueNotifier(null);
  final scroll = ScrollController();
  late int profile;
  bool girne = false;
  bool services = true;
  bool alternative = true;
  bool campusFocus = false;
  bool broader = false;
  int revision = 0;
  PreviewPath? chosen;

  @override
  void initState() {
    super.initState();
    profile = previewProfileIndex(widget.profile);
  }

  @override
  void dispose() {
    hits.dispose();
    scroll.dispose();
    super.dispose();
  }

  List<PreviewPath> get paths =>
      previewPaths(girne: girne, services: services, alternative: alternative);

  void frame({
    bool? city,
    bool campus = false,
    bool wide = false,
    PreviewPath? focus,
    bool? visible,
  }) {
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      girne = city ?? girne;
      if (visible != null) {
        if (girne) {
          alternative = visible;
        } else {
          services = visible;
        }
      }
      campusFocus = campus;
      broader = wide;
      chosen = focus;
      revision++;
    });
  }

  Color color(PathKind kind) => switch (kind) {
    PathKind.campus => ink,
    PathKind.pedestrian => teal,
    PathKind.service => amber,
    PathKind.steps => red,
    PathKind.around => blue,
  };

  Widget legend(Color line, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 18, height: 5, color: line),
      const SizedBox(width: 7),
      Flexible(child: Text(label, style: const TextStyle(fontSize: 13))),
    ],
  );

  Future<void> browse(List<PreviewPath> items, {bool overlap = false}) async {
    final picked = await showModalBottomSheet<PreviewPath>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => FractionallySizedBox(
        heightFactor: .78,
        child: SafeArea(
          child: Column(
            children: [
              ListTile(
                title: Text(overlap ? 'Paths near your tap' : 'Browse paths'),
                subtitle: const Text(
                  'Map estimates only. Select a line to inspect it.',
                ),
                trailing: IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final p = items[i];
                    return ListTile(
                      key: ValueKey('path-item-${p.id}'),
                      selected: p.id == chosen?.id,
                      leading: Icon(
                        p.kind == PathKind.steps
                            ? Icons.stairs
                            : Icons.timeline,
                        color: color(p.kind),
                      ),
                      title: Text(p.name),
                      subtitle: Text('${p.metres} m · Unverified'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.pop(ctx, p),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && picked != null) frame(focus: picked);
  }

  void tapped() {
    final ids = hits.value?.hitValues.toSet();
    if (ids == null || ids.isEmpty) return;
    final matches = paths.where((p) => ids.contains(p.id)).toList();
    if (matches.length == 1) {
      frame(focus: matches.single);
    } else if (matches.isNotEmpty) {
      browse(matches, overlap: true);
    }
  }

  Polyline<String> stroke(PreviewPath p) {
    final active = chosen?.id == p.id;
    return Polyline<String>(
      points: p.points,
      hitValue: p.id,
      color: color(p.kind),
      strokeWidth: active
          ? 8
          : p.kind == PathKind.steps
          ? 7
          : p.kind == PathKind.service
          ? 3.5
          : 5,
      borderColor: Colors.white,
      borderStrokeWidth: active ? 3 : 1.5,
    );
  }

  Widget map() {
    final items = paths;
    final pick = chosen;
    final fit =
        pick?.points ??
        (campusFocus
            ? [for (final line in data.pilotLines) ...line]
            : [for (final p in items) ...p.points]);
    final centre = LatLng(
      (data.steps.first.latitude + data.steps.last.latitude) / 2,
      (data.steps.first.longitude + data.steps.last.longitude) / 2,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final horizontal = math.min(42.0, box.maxWidth * .16);
        final top = math.min(
          girne ? 105.0 : 64.0,
          box.maxHeight * (girne ? .43 : .30),
        );
        final bottom = math.min(38.0, box.maxHeight * .19);
        return Stack(
          fit: StackFit.expand,
          children: [
            FlutterMap(
              key: ValueKey('survey-map-$girne-$revision'),
              options: MapOptions(
                initialCameraFit: CameraFit.bounds(
                  bounds: LatLngBounds.fromPoints(fit),
                  padding: EdgeInsets.fromLTRB(
                    horizontal,
                    top,
                    horizontal,
                    bottom,
                  ),
                  maxZoom: broader
                      ? 17.0
                      : girne
                      ? 21.0
                      : 20.0,
                ),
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
                    userAgentPackageName:
                        'com.ahmetsenel.fiu.accessiblenavigation',
                    maxNativeZoom: 19,
                    maxZoom: 21,
                  ),
                GestureDetector(
                  onTap: tapped,
                  child: PolylineLayer<String>(
                    hitNotifier: hits,
                    minimumHitbox: 14,
                    simplificationTolerance: 0,
                    polylines: [
                      for (final p in items.reversed)
                        if (p.id != pick?.id) stroke(p),
                      if (pick != null) stroke(pick),
                    ],
                  ),
                ),
                if (girne)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: centre,
                        width: 88,
                        height: 86,
                        child: Stack(
                          key: const ValueKey('survey-stairs-marker'),
                          alignment: Alignment.center,
                          children: [
                            Positioned(
                              top: 0,
                              child: Semantics(
                                button: true,
                                label: 'Inspect mapped steps',
                                excludeSemantics: true,
                                onTap: () => frame(focus: items.first),
                                child: GestureDetector(
                                  onTap: () => frame(focus: items.first),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: red,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 2,
                                      ),
                                    ),
                                    child: const Text(
                                      'Steps',
                                      textScaler: TextScaler.noScaling,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            IgnorePointer(
                              child: Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: red,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            Positioned(
              top: 6,
              left: 8,
              right: 8,
              child: Row(
                children: [
                  Flexible(
                    flex: 4,
                    child: Material(
                      color: Colors.white,
                      elevation: 2,
                      borderRadius: BorderRadius.circular(14),
                      child: TextButton.icon(
                        key: ValueKey(
                          girne
                              ? 'survey-girne-focus'
                              : (campusFocus
                                    ? 'survey-fiu-overview'
                                    : 'survey-fiu-focus'),
                        ),
                        icon: Icon(
                          (girne ? broader : !campusFocus)
                              ? Icons.zoom_in
                              : Icons.zoom_out,
                          size: 18,
                        ),
                        label: Text(
                          girne
                              ? (broader ? 'Path detail' : 'Wider area')
                              : (campusFocus ? 'All paths' : 'FIU campus'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: () => girne
                            ? frame(wide: !broader)
                            : frame(campus: !campusFocus),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Material(
                    elevation: 2,
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    child: IconButton(
                      tooltip: 'Fit study area',
                      icon: const Icon(Icons.zoom_out_map, color: ink),
                      onPressed: () => frame(),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              bottom: 0,
              right: 0,
              left: 0,
              child: Align(
                alignment: Alignment.bottomRight,
                child: Material(
                  color: Colors.white,
                  child: InkWell(
                    onTap: () async {
                      try {
                        if (await launchUrl(
                          Uri.parse('https://www.openstreetmap.org/copyright'),
                        )) {
                          return;
                        }
                      } catch (_) {
                        // The OS can refuse an external link.
                      }
                      if (context.mounted) {
                        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                          const SnackBar(
                            content: Text('Source link unavailable.'),
                          ),
                        );
                      }
                    },
                    child: const Padding(
                      padding: EdgeInsets.all(5),
                      child: Text(
                        '© OpenStreetMap contributors · ODbL',
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(fontSize: 11, color: ink),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget details() {
    final sample = mobilitySamples[profile];
    final pick = chosen;
    final items = paths;
    return SingleChildScrollView(
      controller: scroll,
      key: ValueKey('survey-details-$girne'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pick != null) ...[
            Semantics(
              liveRegion: true,
              child: Container(
                key: const ValueKey('path-inspection'),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xffe7f6f2),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pick.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '${pick.metres} m · Estimated length along the map line',
                    ),
                    const SizedBox(height: 6),
                    Text('${sample.label} · ${pick.assessment(profile)}'),
                    if (pick.kind == PathKind.steps)
                      const Text(
                        'OSM reports two steps without a ramp or handrail.',
                      ),
                    if (pick.kind == PathKind.around)
                      const Text(
                        'Kerbs and travel direction still need checking.',
                      ),
                    TextButton.icon(
                      key: const ValueKey('path-clear'),
                      icon: const Icon(Icons.close),
                      label: const Text('Clear selection'),
                      onPressed: () => frame(),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Text(
            girne ? 'Steps and nearby footpaths' : 'FIU and nearby streets',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 5),
          Text(
            '${sample.label} · Profile defaults only',
            key: const ValueKey('preview-profile'),
            style: const TextStyle(color: teal, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              if (girne) ...[
                legend(red, 'Steps · ${data.stairsLength} m'),
                if (alternative)
                  legend(blue, 'Other path · ${data.detourLength} m'),
              ] else ...[
                legend(ink, 'Campus pilot'),
                legend(teal, 'Pedestrian paths'),
                if (services) legend(amber, 'Other service roads'),
              ],
            ],
          ),
          SwitchListTile(
            key: const ValueKey('survey-toggle'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              girne
                  ? 'Show ${data.detourLength} m path'
                  : 'Show other service roads',
            ),
            value: girne ? alternative : services,
            onChanged: (value) => frame(visible: value),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton.icon(
                key: const ValueKey('path-browser'),
                icon: const Icon(Icons.list, size: 20),
                label: Text('Browse paths (${items.length})'),
                onPressed: () => browse(items),
              ),
              OutlinedButton.icon(
                key: const ValueKey('survey-compare'),
                icon: const Icon(Icons.compare_arrows),
                label: const Text('Compare profiles'),
                onPressed: () {
                  Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => MobilityCheck(
                        girne: girne,
                        initialIndex: profile,
                        showOther: alternative,
                        onProfile: (index) {
                          if (mounted) setState(() => profile = index);
                        },
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text('Tap a map line or choose a path from the list.'),
          const Divider(height: 22),
          if (girne) ...[
            const Text(
              'Wheelchair access unknown',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const Text(
              'The OpenStreetMap snapshot lists two steps with no ramp and no handrail.',
            ),
            if (alternative) ...[
              const SizedBox(height: 6),
              const Text(
                'Four footpaths connect the same endpoints. No stairs are mapped on them. Slope, width, kerbs and travel direction still need checking.',
              ),
            ],
            const SizedBox(height: 8),
            const Text(
              'OSM way 638710929 · Horizontal distance only. Step height and slope are unknown.',
            ),
          ] else ...[
            Text(
              '${data.pilotLines.length} campus service roads · ${data.pedestrianLines.length} nearby footpaths'
              '${services ? ' · ${data.serviceLines.length} other service roads' : ''}',
            ),
            const SizedBox(height: 8),
            const Text(
              'The full FIU dataset has ${data.nodeCount} map points. Only the original campus network is used for planning.',
            ),
            const SizedBox(height: 8),
            const Text(
              'Pedestrian access is unconfirmed. The limited wheelchair access tag covers FIU as a whole. Individual entrances are unverified.',
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Path preview')),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              children: [
                for (final city in [false, true])
                  ChoiceChip(
                    key: ValueKey(city ? 'survey-girne' : 'survey-fiu'),
                    label: Text(city ? 'Girne' : 'FIU area'),
                    selected: girne == city,
                    onSelected: (_) => frame(city: city),
                  ),
              ],
            ),
          ),
          const ColoredBox(
            color: Color(0xfffff3d3),
            child: SizedBox(
              width: double.infinity,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Text(
                  'Unverified paths · Do not use for navigation.',
                  style: TextStyle(color: Color(0xff654500)),
                ),
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                if (box.maxWidth >= 800 ||
                    (box.maxHeight < 330 && box.maxWidth >= 520)) {
                  return Row(
                    children: [
                      Expanded(flex: 5, child: map()),
                      Expanded(flex: 4, child: details()),
                    ],
                  );
                }
                return Column(
                  children: [
                    Expanded(child: map()),
                    Expanded(child: details()),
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
