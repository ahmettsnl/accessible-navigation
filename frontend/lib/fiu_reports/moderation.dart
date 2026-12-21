import 'package:material_ui/material_ui.dart';
import 'moderation_api.dart';
import 'report_api.dart';

const _ink = Color(0xFF102E38);

class ModerationPage extends StatefulWidget {
  final ModerationApi api;
  final VoidCallback onBack, onChanged, onExpired;
  const ModerationPage({
    super.key,
    required this.api,
    required this.onBack,
    required this.onChanged,
    required this.onExpired,
  });
  @override
  State<ModerationPage> createState() => _ModerationPageState();
}

class _ModerationPageState extends State<ModerationPage> {
  List<ReviewItem> items = [];
  String? error, notice;
  bool busy = true;
  String filter = 'active';

  @override
  void initState() {
    super.initState();
    load();
  }

  void failure(Object e) {
    if (e is ReportError && e.expired) {
      widget.onExpired();
      return;
    }
    setState(() {
      error = e is ReportError ? e.message : 'Could not load the review queue.';
      busy = false;
      items = [];
    });
  }

  Future<void> load({String? message}) async {
    setState(() {
      busy = true;
      error = null;
      notice = message;
      items = [];
    });
    try {
      final result = await widget.api.list();
      if (mounted) {
        setState(() {
          items = result;
          busy = false;
        });
      }
    } catch (e) {
      if (mounted) {
        failure(e);
      }
    }
  }

  String verb(String status) =>
      const {
        'approved': 'Approve',
        'rejected': 'Reject',
        'resolved': 'Resolve',
      }[status] ??
      status;

  Future<void> confirm(ReviewItem item, String status) async {
    if (busy) {
      return;
    }
    var note = '';
    final accepted = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text('${verb(status)} report #${item.report.id}?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status == 'approved'
                      ? 'Approve only after checking the obstacle and affected segment. It will become public and may change routes.'
                      : status == 'resolved'
                      ? 'Confirm that the obstacle has been removed. Its active routing effect will end.'
                      : 'Reject an inaccurate or unverified report. It will remain private.',
                ),
                const SizedBox(height: 14),
                TextField(
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 500,
                  autofocus: true,
                  onChanged: (v) => update(() => note = v),
                  decoration: const InputDecoration(
                    labelText: 'Review note',
                    hintText:
                        'Reason for this decision (at least 5 characters)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: note.trim().length < 5
                  ? null
                  : () => Navigator.pop(ctx, note.trim()),
              child: Text(verb(status)),
            ),
          ],
        ),
      ),
    );
    if (!mounted || accepted == null || busy) {
      return;
    }
    setState(() {
      busy = true;
      error = notice = null;
    });
    try {
      final updated = await widget.api.review(item, status, accepted);
      if (!mounted) {
        return;
      }
      widget.onChanged();
      await load(
        message: 'Report #${updated.report.id}: ${updated.report.state}.',
      );
    } catch (e) {
      if (mounted) {
        // A request may have succeeded but its response may have been lost.
        widget.onChanged();
        failure(e);
      }
    }
  }

  Widget card(ReviewItem item) {
    final r = item.report;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '#${r.id} · ${r.label}',
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                ),
                Flexible(
                  child: Text(
                    r.state,
                    style: TextStyle(
                      color: r.status == 'pending'
                          ? const Color(0xFF805100)
                          : _ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Area #${item.area} · ${r.edge == null ? 'No linked segment' : 'Segment #${r.edge}'}',
            ),
            if (r.description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(r.description),
              ),
            if (r.status == 'pending' && r.edge == null)
              const Text(
                'A linked segment is required to approve in this interface.',
              ),
            if (item.actions.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final action in item.actions)
                    if (action == 'approved')
                      FilledButton.icon(
                        key: ValueKey('review-${r.id}-$action'),
                        onPressed: busy ? null : () => confirm(item, action),
                        icon: const Icon(Icons.check),
                        label: Text(verb(action)),
                      )
                    else
                      OutlinedButton(
                        key: ValueKey('review-${r.id}-$action'),
                        onPressed: busy ? null : () => confirm(item, action),
                        child: Text(verb(action)),
                      ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = items
        .where(
          (r) =>
              filter == 'all' ||
              (filter == 'active'
                  ? ['pending', 'approved'].contains(r.report.status)
                  : r.report.status == filter),
        )
        .toList();
    return Scaffold(
      backgroundColor: const Color(0xFFF0F6F5),
      appBar: AppBar(
        backgroundColor: _ink,
        foregroundColor: Colors.white,
        leading: IconButton(
          tooltip: 'Back to reports',
          onPressed: busy ? null : widget.onBack,
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Review reports'),
        actions: [
          IconButton(
            tooltip: 'Refresh review queue',
            onPressed: busy ? null : () => load(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Campus report moderation',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text('Area #${widget.api.pilot.area} · Administrator access'),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final entry in const {
                        'active': 'Active',
                        'pending': 'Pending',
                        'approved': 'Approved',
                        'all': 'All',
                      }.entries)
                        ChoiceChip(
                          label: Text(entry.value),
                          selected: filter == entry.key,
                          onSelected: busy
                              ? null
                              : (_) => setState(() => filter = entry.key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (busy) const LinearProgressIndicator(),
                  if (error != null || notice != null)
                    Semantics(
                      liveRegion: true,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          error ?? notice!,
                          style: TextStyle(
                            color: error == null
                                ? _ink
                                : const Color(0xFF8A3011),
                          ),
                        ),
                      ),
                    ),
                  if (error != null)
                    OutlinedButton(
                      onPressed: () => load(),
                      child: const Text('Refresh reports'),
                    ),
                  if (!busy && error == null && visible.isEmpty)
                    const Text('No matching reports.'),
                  for (final item in visible) card(item),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
