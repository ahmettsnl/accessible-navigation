import '../app_text.dart';
import 'package:material_ui/material_ui.dart';
import '../fiu_campus/places.dart';
import '../fiu_pilot/api.dart';
import 'report_api.dart';

const _ink = Color(0xFF102E38);
const _hint = TextStyle(color: Color(0xFF425F64), height: 1.45);

class ReportsPage extends StatefulWidget {
  final ReportApi? api;
  final int? initialPoint;
  final int selection;
  final VoidCallback onLogin, onExpired;
  final VoidCallback? onReview;
  const ReportsPage({
    super.key,
    required this.api,
    required this.onLogin,
    required this.onExpired,
    this.initialPoint,
    this.selection = 0,
    this.onReview,
  });
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  final notes = TextEditingController();
  Map<int, StopPoint> points = {};
  List<Segment> links = [];
  List<Report> history = [];
  int? selected;
  Segment? edge;
  String? category, error, success;
  bool loading = false, sending = false, reviewing = false;
  int version = 0;
  bool get busy => loading || sending;

  @override
  void initState() {
    super.initState();
    if (widget.api != null) {
      loadPoints();
    }
  }

  @override
  void didUpdateWidget(ReportsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.api != null &&
        widget.selection != oldWidget.selection &&
        !sending) {
      reviewing = false;
      notes.clear();
      category = null;
      loadPoints();
    }
  }

  @override
  void dispose() {
    notes.dispose();
    super.dispose();
  }

  void failure(Object e) {
    if (e is ReportError && e.expired) {
      widget.onExpired();
      return;
    }
    setState(() {
      loading = sending = false;
      error = e is ReportError || e is PilotError
          ? e.toString()
          : 'Could not complete the request. Check My reports before retrying.';
    });
  }

  Future<void> loadPoints() async {
    final id = ++version;
    setState(() {
      loading = true;
      points = {};
      selected = null;
      edge = null;
      links = [];
      error = success = null;
    });
    try {
      final result = await widget.api!.pilot.load();
      if (!mounted || id != version) {
        return;
      }
      setState(() {
        points = result;
        loading = false;
      });
      final initial = widget.initialPoint;
      if (initial != null && points.containsKey(initial)) {
        await choose(initial);
      }
    } catch (e) {
      if (mounted && id == version) {
        failure(e);
      }
    }
  }

  Future<void> choose(int point) async {
    final id = ++version;
    setState(() {
      selected = point;
      links = [];
      edge = null;
      loading = true;
      success = error = null;
    });
    try {
      final result = await widget.api!.segments(point, points);
      if (!mounted || id != version) {
        return;
      }
      setState(() {
        loading = false;
        links = result;
        if (links.isEmpty) {
          error = 'No outdoor segments found. Choose another point.';
        }
      });
    } catch (e) {
      if (mounted && id == version) {
        failure(e);
      }
    }
  }

  Future<void> readHistory() async {
    final id = ++version;
    setState(() {
      reviewing = loading = true;
      history = [];
      error = success = null;
    });
    try {
      final result = await widget.api!.mine();
      if (!mounted || id != version) {
        return;
      }
      setState(() {
        history = result;
        loading = false;
      });
    } catch (e) {
      if (mounted && id == version) {
        failure(e);
      }
    }
  }

  Future<void> send() async {
    if (busy || edge == null || category == null) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      sending = true;
      success = error = null;
    });
    try {
      final item = await widget.api!.submit(edge!, category!, notes.text);
      if (!mounted) {
        return;
      }
      setState(() {
        sending = false;
        success =
            'Report #${item.id} submitted. Pending review. It is not public yet.';
        notes.clear();
        edge = null;
        category = null;
      });
    } catch (e) {
      if (mounted) {
        failure(e);
      }
    }
  }

  String point(int id) => '${pointName(points[id]!)} (#$id)';

  Widget notice() => Semantics(
    liveRegion: true,
    child: Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: error == null
            ? const Color(0xFFD8F4EA)
            : const Color(0xFFFFECE4),
      ),
      child: Text(
        error ?? success ?? '',
        style: TextStyle(
          color: error == null ? _ink : const Color(0xFF852C0D),
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );

  Widget menu<T extends Object>(
    String title,
    T? value,
    Map<T, String> values,
    ValueChanged<T> pick,
  ) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: title,
        floatingLabelBehavior: FloatingLabelBehavior.always,
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          key: ValueKey(title),
          value: value,
          isExpanded: true,
          isDense: true,
          hint: const Text('Select…'),
          menuMaxHeight: 340,
          items: [
            for (final item in values.entries)
              DropdownMenuItem(
                value: item.key,
                child: Text(item.value, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: busy || values.isEmpty
              ? null
              : (v) {
                  if (v != null) {
                    pick(v);
                  }
                },
        ),
      ),
    ),
  );

  List<Widget> form() {
    final ids = points.keys.toList()
      ..sort((a, b) => point(a).compareTo(point(b)));
    return [
      const Text(
        'Choose the two ends of the affected outdoor segment. Reports require administrator approval before publication.',
        style: _hint,
      ),
      if (points.isNotEmpty) ...[
        menu<int>('Near campus point', selected, {
          for (final id in ids) id: point(id),
        }, choose),
        menu<Segment>(
          'Connecting segment',
          edge,
          {for (final s in links) s: '${point(s.other)} · #${s.id}'},
          (s) => setState(() {
            edge = s;
            success = error = null;
          }),
        ),
        if (edge != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Segment #${edge!.id} · ${point(edge!.near)} — ${point(edge!.other)}',
              style: _hint,
            ),
          ),
        menu<String>(
          'Obstacle type',
          category,
          reportTypes,
          (type) => setState(() {
            category = type;
            success = error = null;
          }),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('reportNotes'),
          controller: notes,
          minLines: 3,
          maxLines: 5,
          maxLength: 500,
          enabled: !busy,
          onChanged: (_) => setState(() {
            success = error = null;
          }),
          decoration: const InputDecoration(
            labelText: 'Description',
            alignLabelWithHint: true,
            hintText: 'What is blocking the path? Give at least 10 characters.',
          ),
        ),
        const Text(
          'Avoid names, contact details and other personal information.',
          style: _hint,
        ),
      ],
      if (success != null || error != null) notice(),
      if (error != null &&
          (points.isEmpty || (selected != null && links.isEmpty)))
        OutlinedButton(
          onPressed: busy
              ? null
              : () {
                  if (selected == null) {
                    loadPoints();
                  } else {
                    choose(selected!);
                  }
                },
          child: const Text(AppText.tryAgain),
        ),
      const SizedBox(height: 16),
      FilledButton.icon(
        key: const ValueKey('sendReport'),
        style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
        onPressed:
            busy ||
                edge == null ||
                category == null ||
                notes.text.trim().length < 10
            ? null
            : send,
        icon: const Icon(Icons.send_outlined),
        label: Text(sending ? 'Sending…' : 'Submit report'),
      ),
    ];
  }

  List<Widget> previous() => [
    if (error != null) notice(),
    if (history.isEmpty && !loading && error == null)
      const Text('No reports yet.', style: _hint),
    for (final r in history) ...[
      Text(
        '#${r.id} · ${r.label}',
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
      ),
      const SizedBox(height: 4),
      Text(
        [r.state, if (r.edge != null) 'Segment #${r.edge}'].join(' · '),
        style: _hint,
      ),
      if (r.description.isNotEmpty) Text(r.description),
      const Divider(height: 30),
    ],
    OutlinedButton.icon(
      onPressed: busy ? null : readHistory,
      icon: const Icon(Icons.refresh),
      label: const Text('Refresh reports'),
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: _ink,
      foregroundColor: Colors.white,
      title: const Text('Campus reports'),
    ),
    backgroundColor: const Color(0xFFF0F6F5),
    body: SafeArea(
      child: SingleChildScrollView(
        key: ValueKey(reviewing),
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 580),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  reviewing ? AppText.myReports : AppText.report,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                if (widget.api == null) ...[
                  const Text(
                    'You can explore both maps as a guest. Sign in to submit an obstacle or view your reports.',
                    style: _hint,
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: widget.onLogin,
                    child: const Text('Sign in to report'),
                  ),
                ] else ...[
                  if (widget.onReview != null)
                    OutlinedButton.icon(
                      onPressed: busy ? null : widget.onReview,
                      icon: const Icon(Icons.admin_panel_settings_outlined),
                      label: const Text('Review reports'),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: busy
                          ? null
                          : () {
                              if (reviewing) {
                                setState(() {
                                  reviewing = false;
                                  error = null;
                                });
                                if (points.isEmpty) {
                                  loadPoints();
                                }
                              } else {
                                readHistory();
                              }
                            },
                      icon: Icon(reviewing ? Icons.add : Icons.history),
                      label: Text(reviewing ? 'New report' : AppText.myReports),
                    ),
                  ),
                  if (busy) const LinearProgressIndicator(),
                  const SizedBox(height: 10),
                  if (reviewing) ...previous() else ...form(),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
