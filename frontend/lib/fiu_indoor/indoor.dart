import '../app_text.dart';
import 'package:material_ui/material_ui.dart';
import '../fiu_campus/places.dart' show searchable, localName;
import '../fiu_pilot/api.dart' show profiles;
import 'directions.dart';
import 'data.dart';
import 'entrance_access.dart';
import 'route.dart';
import 'viewer.dart';

const _ink = Color(0xFF102E38);
const _green = Color(0xFF006D5F);

class IndoorPage extends StatefulWidget {
  final String mobility;
  final ValueChanged<String>? onMobilityChanged;
  const IndoorPage({
    super.key,
    this.mobility = 'standard',
    this.onMobilityChanged,
  });
  @override
  State<IndoorPage> createState() => _IndoorPageState();
}

class _IndoorPageState extends State<IndoorPage> {
  Level floor = Level.ground;
  Place? a, b;
  Map<Level, List<Offset>> lines = {};
  bool get cross => a != null && b != null && a!.floor != b!.floor;

  final _scroll = ScrollController();
  late String _profile = widget.mobility;
  late bool _fewer = fewerByDefault(_profile);
  List<IndoorStep> _steps = const [];
  int _index = 0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(IndoorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mobility != oldWidget.mobility && widget.mobility != _profile) {
      _profile = widget.mobility;
      _fewer = fewerByDefault(_profile);
      _refreshPlan();
    }
  }

  void _refreshPlan() {
    _index = 0;
    floor = a?.floor ?? b?.floor ?? floor;
    lines = {};
    _steps = const [];
    if (a != null && b != null) {
      lines = indoorPath(a!, b!, fewerTurns: _fewer);
      _steps = indoorSteps(a!, b!, lines);
    }
  }

  void _top() {
    if (_scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  void select(Place? from, Place? to) {
    setState(() {
      a = from;
      b = to;
      _refreshPlan();
    });
    _top();
  }

  void _go(int index) {
    setState(() {
      _index = index;
      floor = _steps[index].floor;
    });
  }

  void _switchFloor(Level next) {
    setState(() {
      floor = next;
      final target = _steps.indexWhere((s) => s.floor == next);
      if (target >= 0) {
        _index = target;
      }
    });
    _top();
  }

  void _choose(String value) {
    if (value == _profile) {
      return;
    }
    setState(() {
      _profile = value;
      _fewer = fewerByDefault(value);
      _refreshPlan();
    });
    widget.onMobilityChanged?.call(value);
    if (_steps.isNotEmpty) {
      _top();
    }
  }

  Widget _mobility() {
    const icons = {
      'standard': Icons.directions_walk_rounded,
      'wheelchair': Icons.accessible_forward,
      'crutches': Icons.accessibility_new_rounded,
      'limited_mobility': Icons.elderly,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          AppText.profile,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: _ink,
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, box) {
            final single =
                box.maxWidth < 300 ||
                MediaQuery.textScalerOf(context).scale(14) > 18;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in profiles.entries)
                  SizedBox(
                    width: single ? box.maxWidth : (box.maxWidth - 8) / 2,
                    child: Semantics(
                      selected: _profile == entry.key,
                      child: OutlinedButton(
                        key: ValueKey('indoor-${entry.key}'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 10,
                          ),
                          minimumSize: const Size(0, 54),
                          backgroundColor: _profile == entry.key
                              ? const Color(0xFFE2F6F0)
                              : Colors.white,
                          foregroundColor: _profile == entry.key
                              ? _green
                              : _ink,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                          side: BorderSide(
                            color: _profile == entry.key
                                ? _green
                                : const Color(0xFFB8CBC9),
                            width: _profile == entry.key ? 2 : 1,
                          ),
                        ),
                        onPressed: () => _choose(entry.key),
                        child: Row(
                          children: [
                            Icon(icons[entry.key], size: 19),
                            const SizedBox(width: 5),
                            Expanded(child: Text(entry.value)),
                            if (_profile == entry.key)
                              const Icon(Icons.check_circle, size: 16),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        SwitchListTile.adaptive(
          key: const ValueKey('indoorFewerTurns'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Prefer fewer turns'),
          subtitle: Text(
            _fewer
                ? 'May take a longer corridor.'
                : 'Use the shortest path on the plan.',
          ),
          value: _fewer,
          onChanged: (value) {
            setState(() {
              _fewer = value;
              _refreshPlan();
            });
            if (_steps.isNotEmpty) {
              _top();
            }
          },
        ),
        Text(indoorHint(_profile), style: const TextStyle(color: _ink)),
      ],
    );
  }

  Widget _directions() {
    final step = _steps[_index];
    if (floor != step.floor) {
      return OutlinedButton(
        onPressed: () => _go(_index),
        child: Text('Resume on ${step.floor.label}'),
      );
    }
    final icon = switch (step.move) {
      Move.start => Icons.trip_origin,
      Move.exit => Icons.meeting_room_outlined,
      Move.left => Icons.turn_left,
      Move.right => Icons.turn_right,
      Move.lift => Icons.elevator_outlined,
      Move.arrive => Icons.flag,
    };
    final last = _index == _steps.length - 1;
    return Container(
      key: const ValueKey('indoorDirections'),
      decoration: BoxDecoration(
        color: _ink,
        borderRadius: BorderRadius.circular(18),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Step ${_index + 1} of ${_steps.length} · ${step.floor.label}',
                  style: const TextStyle(
                    color: Color(0xFFA5EED8),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(icon, color: Colors.white, size: 28),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        step.text,
                        key: const ValueKey('indoorStepText'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: (_index + 1) / _steps.length,
            color: const Color(0xFF8FE5C7),
            backgroundColor: const Color(0xFF486066),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  key: const ValueKey('indoorPrevious'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    disabledForegroundColor: Colors.white54,
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                  ),
                  onPressed: _index == 0 ? null : () => _go(_index - 1),
                  child: const Text('Previous'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: FilledButton(
                  key: const ValueKey('indoorNext'),
                  style: FilledButton.styleFrom(
                    foregroundColor: _ink,
                    backgroundColor: const Color(0xFF98E9CF),
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                  ),
                  onPressed: () => _go(last ? 0 : _index + 1),
                  child: Text(
                    last
                        ? 'Restart'
                        : step.move == Move.lift
                        ? 'Next floor'
                        : 'Next',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${profiles[_profile]} · ${_fewer ? "Fewer turns" : "Shortest path"}',
            style: const TextStyle(color: Color(0xFFCAE8E5)),
          ),
        ],
      ),
    );
  }

  Future<void> pick(bool first) async {
    var q = '';
    final other = first ? b : a;
    final rank = [floor, ...Level.values.where((f) => f != floor)];
    final answer = await showDialog<Place>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final items = [
            for (final l in rank)
              for (final p in places)
                if (p.floor == l &&
                    p != other &&
                    searchable(
                      '${p.title} ${localName(p.name)} ${localName(l.label)}',
                    ).replaceAll(' ', '').contains(q))
                  p,
          ];
          return Dialog(
            insetPadding: const EdgeInsets.all(14),
            backgroundColor: Colors.white,
            child: SizedBox(
              width: 460,
              height: 540,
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
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    TextField(
                      autofocus: true,
                      decoration: const InputDecoration(
                        hintText: 'Search rooms and services',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (v) =>
                          update(() => q = searchable(v).replaceAll(' ', '')),
                    ),
                    Expanded(
                      child: items.isEmpty
                          ? const Center(child: Text('No matches found.'))
                          : ListView.builder(
                              itemCount: items.length,
                              itemBuilder: (context, i) {
                                final p = items[i];
                                return ListTile(
                                  title: Text(p.name),
                                  subtitle: Text(p.floor.label),
                                  leading: const Icon(Icons.place_outlined),
                                  onTap: () => Navigator.pop(context, p),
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
    if (!mounted || answer == null) {
      return;
    }
    if (first) {
      select(answer, b);
    } else {
      select(a, answer);
    }
  }

  Widget field(bool first) {
    final p = first ? a : b;
    return Material(
      color: const Color(0xFFF0F5F5),
      borderRadius: BorderRadius.circular(14),
      child: ListTile(
        key: ValueKey(first ? 'indoorFrom' : 'indoorTo'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        leading: Icon(
          first ? Icons.trip_origin : Icons.flag,
          color: first ? _green : const Color(0xFF344ACB),
        ),
        title: Text(p?.name ?? (first ? AppText.from : AppText.to)),
        subtitle: p == null ? null : Text(p.floor.label),
        trailing: const Icon(Icons.search),
        onTap: () => pick(first),
      ),
    );
  }

  String get liftLabel => lines[a!.floor]!.last == rightLift[a!.floor]
      ? AppText.wingLift
      : AppText.centralLift;

  String summary() {
    if (a == null && b == null) {
      return 'Choose a place to locate it on the plan. Select a second place to preview the route.';
    }
    if (a == null || b == null) {
      final p = a ?? b!;
      return p.floor == floor ? p.title : 'Selected floor · ${p.floor.label}';
    }
    if (lines.isEmpty) {
      if (a!.floor == Level.first && b!.floor == Level.first) {
        return 'The plan shows steps between the wings. No step-free link has been verified, so no route is shown.';
      }
      return 'No preview available for these points.';
    }
    if (!lines.containsKey(floor)) {
      return 'Switch to the starting floor · ${a!.floor.label}';
    }
    if (!cross) {
      return 'A  ${a!.name}   →   B  ${b!.name}';
    }
    if (floor == a!.floor) {
      return lines[floor]!.length == 1
          ? '1/2   $liftLabel · Change floors'
          : '1/2   ${a!.name} → $liftLabel';
    }
    return lines[floor]!.length == 1
        ? '2/2   $liftLabel · Destination'
        : '2/2   $liftLabel → ${b!.name}';
  }

  Widget _entranceButton() => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: OutlinedButton.icon(
      key: const ValueKey('indoorBuildingAccess'),
      icon: const Icon(Icons.accessible),
      label: const Text('FIU building access · Not verified'),
      onPressed: () =>
          showFiuAccess(context, profile: _profile, from: a, to: b),
    ),
  );

  Widget panel() => SingleChildScrollView(
    controller: _scroll,
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Floor plan',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: _ink,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            IconButton(
              tooltip: AppText.reverse,
              onPressed: a != null && b != null ? () => select(b, a) : null,
              icon: const Icon(Icons.swap_vert),
            ),
            IconButton(
              tooltip: 'Clear',
              onPressed: () => select(null, null),
              icon: const Icon(Icons.restart_alt),
            ),
          ],
        ),
        if (_steps.isNotEmpty) ...[_directions(), const SizedBox(height: 12)],
        field(true),
        const SizedBox(height: 8),
        field(false),
        if (isFiuHall(a) || isFiuHall(b)) _entranceButton(),
        const SizedBox(height: 14),
        Semantics(
          liveRegion: true,
          child: Text(
            summary(),
            style: const TextStyle(
              color: _ink,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (cross && lines.isNotEmpty) ...[
          const SizedBox(height: 8),
          const Text(
            'Lift connections are inferred from the plans. Floors served, operating status and accessibility are unverified.',
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () =>
                _switchFloor(floor == a!.floor ? b!.floor : a!.floor),
            icon: const Icon(Icons.layers),
            label: Text(
              floor == a!.floor
                  ? 'Continue · ${b!.floor.label}'
                  : 'Back to start · ${a!.floor.label}',
            ),
          ),
        ] else if (a == null && b == null) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.route_outlined),
            label: const Text('Example · Pastry Shop → CR 129'),
            onPressed: () => select(
              places.singleWhere((p) => p.name == AppText.pastry),
              places.singleWhere((p) => p.name == 'CR 129'),
            ),
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            icon: const Icon(Icons.route_outlined),
            label: const Text('Example · Pastry Shop → Library'),
            onPressed: () => select(
              places.firstWhere((p) => p.name == AppText.pastry),
              places.firstWhere((p) => p.name == AppText.library),
            ),
          ),
        ],
        _mobility(),
        if (!isFiuHall(a) && !isFiuHall(b)) _entranceButton(),
        const SizedBox(height: 14),
        Text(
          '${places.where((p) => p.floor == floor).length} marked places · ${floor.label}',
          style: const TextStyle(color: Color(0xFF466267)),
        ),
        const SizedBox(height: 6),
        const Text(
          'Source: FIU floor plans. Markers show approximate locations on the corridor side of each room.',
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final single = a ?? b;
    final line =
        lines[floor] ??
        (lines.isEmpty &&
                single != null &&
                single.floor == floor &&
                (a == null || b == null)
            ? [single.at]
            : <Offset>[]);
    final first = cross && floor != a!.floor
        ? (line.length == 1 ? 'B' : '↕')
        : a == null
        ? 'B'
        : 'A';
    final last = cross && floor == a!.floor ? '↕' : 'B';
    final viewer = FloorViewer(
      floor: floor,
      line: line,
      first: first,
      last: last,
      active: _steps.isNotEmpty && _steps[_index].floor == floor
          ? _steps[_index].segment
          : const <Offset>[],
      description: summary(),
    );
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _ink,
        foregroundColor: Colors.white,
        title: const Text(
          'FIU Indoor Navigation',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              color: const Color(0xFFFFF1D1),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: const Text(
                AppText.indoorWarning,
                style: TextStyle(color: Color(0xFF684000)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<Level>(
                  segments: [
                    for (final l in Level.values)
                      ButtonSegment(value: l, label: Text(l.label)),
                  ],
                  selected: {floor},
                  onSelectionChanged: (v) => _switchFloor(v.first),
                ),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (_, size) {
                  if (size.maxWidth >= 820 ||
                      (size.maxWidth >= 580 && size.maxHeight < 380)) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: size.maxWidth >= 820 ? 385 : 282,
                          child: panel(),
                        ),
                        Expanded(child: viewer),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      Expanded(flex: 5, child: viewer),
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
}
