import '../app_text.dart';
import 'package:material_ui/material_ui.dart';
import '../fiu_campus/places.dart' show searchable, localName;
import 'data.dart';
import 'route.dart';
import 'viewer.dart';

const _ink = Color(0xFF102E38);
const _green = Color(0xFF006D5F);

class IndoorPage extends StatefulWidget {
  const IndoorPage({super.key});
  @override
  State<IndoorPage> createState() => _IndoorPageState();
}

class _IndoorPageState extends State<IndoorPage> {
  Level floor = Level.ground;
  Place? a, b;
  Map<Level, List<Offset>> lines = {};
  bool get cross => a != null && b != null && a!.floor != b!.floor;

  void select(Place? from, Place? to) {
    setState(() {
      a = from;
      b = to;
      lines = from != null && to != null ? preview(from, to) : {};
      floor = from?.floor ?? to?.floor ?? floor;
    });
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

  Widget panel() => SingleChildScrollView(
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
        field(true),
        const SizedBox(height: 8),
        field(false),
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
                setState(() => floor = floor == a!.floor ? b!.floor : a!.floor),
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
                  onSelectionChanged: (v) => setState(() => floor = v.first),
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
