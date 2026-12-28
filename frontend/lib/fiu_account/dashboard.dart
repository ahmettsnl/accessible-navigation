import 'package:material_ui/material_ui.dart';

import '../fiu_reports/report_demo.dart';
import 'dashboard_api.dart';

const _ink = Color(0xff102e38);
const _teal = Color(0xff006d5f);
const _sub = Color(0xff455c64);
const _title = TextStyle(
  color: _ink,
  fontWeight: FontWeight.w800,
  fontSize: 20,
);
const _hint = TextStyle(color: _sub, height: 1.4);
const _gap = SizedBox(height: 14);

enum DashboardAction { review, expired }

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key, required this.api});
  final DashboardApi api;
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  Summary? stats;
  Directory? directory;
  String filter = 'all';
  List<int?> pages = [null];
  bool loading = true, showingUsers = false, fetchingUsers = false;
  String? problem, userProblem;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool get current => mounted && ModalRoute.of(context)?.isCurrent == true;

  Future<void> _load() async {
    setState(() {
      loading = true;
      stats = null;
      directory = null;
      showingUsers = false;
      problem = userProblem = null;
    });
    try {
      final value = await widget.api.summary();
      if (mounted) {
        setState(() {
          stats = value;
          loading = false;
        });
      }
    } on DashboardFailure catch (e) {
      if (!mounted) {
        return;
      }
      if (e.expired && current) {
        Navigator.pop(context, DashboardAction.expired);
        return;
      }
      setState(() {
        loading = false;
        problem = e.message;
      });
    }
  }

  Future<void> _users(String choice, List<int?> stack) async {
    if (fetchingUsers || loading) {
      return;
    }
    setState(() {
      fetchingUsers = showingUsers = true;
      pages = stack;
      filter = choice;
      userProblem = null;
      directory = null;
    });
    try {
      final value = await widget.api.directory(choice, before: stack.last);
      if (mounted) {
        setState(() {
          directory = value;
          fetchingUsers = false;
        });
      }
    } on DashboardFailure catch (e) {
      if (!mounted) {
        return;
      }
      if (e.expired && current) {
        Navigator.pop(context, DashboardAction.expired);
        return;
      }
      setState(() {
        userProblem = e.message;
        fetchingUsers = false;
      });
    }
  }

  Widget _box(Widget child, {bool dark = false}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: dark ? _ink : Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: dark ? _ink : const Color(0xffdae6e4)),
    ),
    child: child,
  );

  Widget _line(String name, int count, Color color) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Container(
          height: 10,
          width: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(name, style: const TextStyle(color: _ink, fontSize: 16)),
        ),
        Text(
          '$count',
          style: const TextStyle(
            color: _ink,
            fontWeight: FontWeight.bold,
            fontSize: 17,
          ),
        ),
      ],
    ),
  );

  Widget _overview(Summary value) {
    final c = value.counts;
    final pending = c['pending']!;
    return _box(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            value.area,
            style: const TextStyle(
              color: Color(0xffa1ebd9),
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              '$pending awaiting review',
              key: const ValueKey('pendingMetric'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 27,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "${c['reports']} reports in total · ${c['new_reports']} in the last 7 days",
            style: const TextStyle(color: Color(0xffd2ecea), fontSize: 15),
          ),
          _gap,
          FilledButton.icon(
            key: const ValueKey('openReviewQueue'),
            onPressed: fetchingUsers
                ? null
                : () => Navigator.pop(context, DashboardAction.review),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xff9de9d7),
              foregroundColor: _ink,
              minimumSize: const Size(48, 48),
            ),
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Review reports'),
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            key: const ValueKey('openReportDemo'),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xffb0f1e4),
              minimumSize: const Size(48, 48),
            ),
            icon: const Icon(Icons.play_circle_outline),
            label: const Text('Try report demo'),
            onPressed: fetchingUsers
                ? null
                : () => Navigator.of(context).push<void>(
                    MaterialPageRoute(builder: (_) => const ReportDemo()),
                  ),
          ),
        ],
      ),
      dark: true,
    );
  }

  Widget _reports(Map<String, int> c) {
    final total = c['reports']!;
    final done = total - c['pending']!;
    final rows = [
      ('Pending', c['pending']!, const Color(0xffa06409)),
      ('Approved', c['approved']!, const Color(0xff315bc0)),
      ('Resolved', c['resolved']!, _teal),
      ('Rejected', c['rejected']!, const Color(0xffaa4050)),
    ];
    return _box(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Report status', style: _title),
          const SizedBox(height: 5),
          if (total == 0)
            const Text('No reports in this area yet.', style: _hint)
          else ...[
            Text(
              '$done of $total reviewed · ${(done * 100 / total).toStringAsFixed(1)}%',
              style: _hint,
            ),
            _gap,
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  height: 12,
                  child: Row(
                    children: [
                      for (final row in rows)
                        if (row.$2 > 0)
                          Expanded(
                            flex: row.$2,
                            child: ColoredBox(
                              color: row.$3,
                              child: const SizedBox.expand(),
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          _gap,
          for (final row in rows) _line(row.$1, row.$2, row.$3),
          if (c['expired_approved']! > 0)
            Text(
              "${c['expired_approved']} expired reports are included in Approved.",
              style: _hint,
            ),
        ],
      ),
    );
  }

  Widget _accounts(Map<String, int> c) {
    return _box(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Accounts', style: _title),
          Text(
            "All areas · ${c['new_accounts']} created in the last 7 days",
            style: _hint,
          ),
          _gap,
          _line('Registered', c['accounts']!, _ink),
          _line('Enabled', c['enabled']!, _teal),
          _line(
            'Disabled',
            c['accounts']! - c['enabled']!,
            const Color(0xffaa4050),
          ),
          _line('Administrators', c['admins']!, const Color(0xff315bc0)),
          const Text(
            'Enabled means the account can sign in. Administrators are included in the totals.',
            style: _hint,
          ),
          _gap,
          OutlinedButton.icon(
            key: const ValueKey('browseAccounts'),
            onPressed: fetchingUsers
                ? null
                : () {
                    if (showingUsers) {
                      setState(() {
                        showingUsers = false;
                        directory = null;
                        userProblem = null;
                      });
                    } else {
                      _users('all', [null]);
                    }
                  },
            icon: Icon(showingUsers ? Icons.expand_less : Icons.people_outline),
            label: Text(showingUsers ? 'Hide accounts' : 'Browse accounts'),
          ),
          if (showingUsers) _list(),
        ],
      ),
    );
  }

  Widget _list() {
    final data = directory;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _gap,
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final pair in const {
              'all': 'All',
              'enabled': 'Enabled',
              'disabled': 'Disabled',
              'admin': 'Admins',
            }.entries)
              ChoiceChip(
                key: ValueKey('filter-${pair.key}'),
                label: Text(pair.value),
                selected: filter == pair.key,
                onSelected: fetchingUsers
                    ? null
                    : (_) => _users(pair.key, [null]),
              ),
          ],
        ),
        _gap,
        if (fetchingUsers) const LinearProgressIndicator(),
        if (userProblem != null)
          _error(userProblem!, () => _users(filter, pages)),
        if (data != null) ...[
          if (data.items.isEmpty)
            const Text('No matching accounts.', style: _hint),
          for (final user in data.items) ...[
            const Divider(),
            Text(
              user.name,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: _ink,
                fontSize: 16,
              ),
            ),
            Text(
              "#${user.id} · ${user.admin ? 'Administrator' : 'User'} · ${user.enabled ? 'Enabled' : 'Disabled'}",
              style: _hint,
            ),
          ],
          _gap,
          if (pages.length > 1 || data.next != null)
            Wrap(
              spacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton(
                  onPressed: pages.length == 1
                      ? null
                      : () =>
                            _users(filter, pages.sublist(0, pages.length - 1)),
                  child: const Text('Previous'),
                ),
                Text('Page ${pages.length}'),
                OutlinedButton(
                  onPressed: data.next == null
                      ? null
                      : () => _users(filter, [...pages, data.next]),
                  child: const Text('Next'),
                ),
              ],
            ),
        ],
      ],
    );
  }

  Widget _error(String message, VoidCallback retry) => Column(
    children: [
      Semantics(liveRegion: true, child: Text(message, style: _hint)),
      _gap,
      OutlinedButton(onPressed: retry, child: const Text('Retry')),
    ],
  );

  Widget _content(Summary value) {
    final time = value.generated;
    final date = MaterialLocalizations.of(context).formatMediumDate(time);
    final hour = TimeOfDay.fromDateTime(time).format(context);
    final reports = _reports(value.counts), users = _accounts(value.counts);
    return LayoutBuilder(
      builder: (context, limits) {
        final wide =
            limits.maxWidth >= 780 &&
            MediaQuery.textScalerOf(context).scale(16) <= 21;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _overview(value),
            _gap,
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: reports),
                  const SizedBox(width: 14),
                  Expanded(child: users),
                ],
              )
            else ...[
              reports,
              _gap,
              users,
            ],
            _gap,
            Text(
              'Updated $date · $hour',
              textAlign: TextAlign.center,
              style: _hint,
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xfff1f6f5),
    appBar: AppBar(
      backgroundColor: _ink,
      foregroundColor: Colors.white,
      title: const Text('Admin dashboard'),
      actions: [
        IconButton(
          tooltip: 'Refresh dashboard',
          icon: const Icon(Icons.refresh),
          onPressed: loading || fetchingUsers ? null : _load,
        ),
      ],
    ),
    body: SafeArea(
      child: loading
          ? const Center(
              child: CircularProgressIndicator(
                semanticsLabel: 'Loading dashboard',
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1040),
                  child: stats == null
                      ? _error(problem ?? 'Dashboard unavailable.', _load)
                      : _content(stats!),
                ),
              ),
            ),
    ),
  );
}
