import 'package:flutter/material.dart';
import '../services/repository.dart';
import '../core/widgets.dart';
import '../core/icons.dart';

/// Backend authorization runs on every RPC; hiding navigation is not the security boundary.
class AdministratorScreen extends StatefulWidget {
  final SupabaseSocialRepository repo;
  const AdministratorScreen({super.key, required this.repo});
  @override
  State<AdministratorScreen> createState() => _AdministratorScreenState();
}

class _AdministratorScreenState extends State<AdministratorScreen> {
  int section = 0, offset = 0;
  bool busy = false;
  String search = '';
  Future<Json>? request;
  Future<bool>? authorization;
  final announcement = TextEditingController(),
      setting = TextEditingController();
  @override
  void initState() {
    super.initState();
    authorization = widget.repo.isAdministrator();
    reload();
  }

  @override
  void dispose() {
    announcement.dispose();
    setting.dispose();
    super.dispose();
  }

  void reload() {
    request = widget.repo.admin(
      ['statistics', 'users', 'reports', 'audit', 'statistics'][section],
      {'search': search, 'offset': offset},
    );
  }

  Future<String?> reason(String title) async {
    final c = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          maxLength: 500,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Required reason'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => c.text.trim().isEmpty
                ? null
                : Navigator.pop(context, c.text.trim()),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    c.dispose();
    return result;
  }

  Future<void> act(String op, Json data) async {
    if (busy) return;
    setState(() => busy = true);
    await attempt(
      context,
      () => widget.repo.admin(op, data),
      success: 'Administrator action recorded.',
    );
    if (mounted)
      setState(() {
        busy = false;
        reload();
      });
  }

  Widget metric(String label, dynamic value) => SizedBox(
    width: 190,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label),
            const SizedBox(height: 8),
            Text('$value', style: Theme.of(context).textTheme.headlineMedium),
          ],
        ),
      ),
    ),
  );
  Widget overview(Json d) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          metric('Registered users', d['totalUsers']),
          metric('Active users · 30 days', d['activeUsers']),
          metric('Joined today · UTC', d['newToday']),
          metric('Joined · 7 days', d['newWeek']),
          metric('Joined · 30 days', d['newMonth']),
          metric('Posts', d['posts']),
          metric('Comments', d['comments']),
          metric('Likes', d['likes']),
          metric('Live stories', d['stories']),
          metric('Conversations', d['conversations']),
          metric('Messages', d['messages']),
          metric('Pending reports', d['pendingReports']),
        ],
      ),
      const SizedBox(height: 24),
      Text(
        'Growth & engagement · last 30 UTC days',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 12),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columns: const [
            DataColumn(label: Text('Date')),
            DataColumn(label: Text('Registrations')),
            DataColumn(label: Text('Posts')),
            DataColumn(label: Text('Comments')),
            DataColumn(label: Text('Likes')),
          ],
          rows: List<Json>.from(d['growth'] ?? []).reversed
              .map(
                (r) => DataRow(
                  cells: [
                    'date',
                    'registrations',
                    'posts',
                    'comments',
                    'likes',
                  ].map((k) => DataCell(Text('${r[k]}'))).toList(),
                ),
              )
              .toList(),
        ),
      ),
      const Text(
        'Active users means unique accounts with app activity recorded within 30 days. Counts are live database queries, not service uptime metrics.',
      ),
    ],
  );
  Widget users(Json d) => Column(
    children: [
      TextField(
        onSubmitted: (v) => setState(() {
          search = v;
          offset = 0;
          reload();
        }),
        decoration: const InputDecoration(
          labelText: 'Search name, username or email · press Enter',
          prefixIcon: Padding(
            padding: EdgeInsets.all(12),
            child: VIcon('search'),
          ),
        ),
      ),
      const SizedBox(height: 12),
      ...List<Json>.from(d['items'] ?? []).map(
        (u) => Card(
          child: ListTile(
            title: Text('${u['name']} · @${u['username'] ?? 'unclaimed'}'),
            subtitle: SelectableText(
              '${u['email']}\nStatus: ${u['status']} · Pending reports: ${u['pending_reports']}\nLast activity: ${u['last_seen_at'] ?? 'Not recorded'}\n${u['reason'] ?? ''}',
            ),
            isThreeLine: true,
            trailing: TextButton(
              onPressed: busy
                  ? null
                  : () async {
                      final op = u['status'] == 'suspended'
                          ? 'restore'
                          : 'suspend';
                      final why = await reason(
                        '${op == 'suspend' ? 'Suspend' : 'Restore'} account',
                      );
                      if (why != null)
                        await act(op, {'targetId': u['id'], 'reason': why});
                    },
              child: Text(u['status'] == 'suspended' ? 'Restore' : 'Suspend'),
            ),
          ),
        ),
      ),
      Row(
        children: [
          TextButton(
            onPressed: offset == 0
                ? null
                : () => setState(() {
                    offset = (offset - 50).clamp(0, 100000);
                    reload();
                  }),
            child: const Text('Previous'),
          ),
          TextButton(
            onPressed: List.from(d['items'] ?? []).length < 50
                ? null
                : () => setState(() {
                    offset += 50;
                    reload();
                  }),
            child: const Text('Next'),
          ),
        ],
      ),
    ],
  );
  Widget reports(Json d) => Column(
    children: [
      const Text(
        'Review only reported content. Private chat evidence is limited to the message explicitly submitted in a report.',
      ),
      ...List<Json>.from(d['items'] ?? []).map(
        (r) => Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r['reason'],
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                SelectableText(
                  '${r['note']}\n${r['post_text'] ?? r['comment_text'] ?? r['story_text'] ?? r['evidence'] ?? ''}\nReport: ${r['id']}',
                ),
                Wrap(
                  spacing: 12,
                  children: ['dismiss', 'remove']
                      .map(
                        (action) => OutlinedButton(
                          onPressed: busy
                              ? null
                              : () async {
                                  final why = await reason(
                                    'Confirm $action decision',
                                  );
                                  if (why != null)
                                    await act('resolveReport', {
                                      'reportId': r['id'],
                                      'action': action,
                                      'note': why,
                                    });
                                },
                          child: Text(
                            action == 'remove'
                                ? 'Remove reported content'
                                : 'Dismiss report',
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          ),
        ),
      ),
      if (List.from(d['items'] ?? []).isEmpty)
        const EmptyState('No pending reports', 'The review queue is clear.'),
      Row(
        children: [
          TextButton(
            onPressed: offset == 0
                ? null
                : () => setState(() {
                    offset = (offset - 50).clamp(0, 100000);
                    reload();
                  }),
            child: const Text('Previous'),
          ),
          TextButton(
            onPressed: List.from(d['items'] ?? []).length < 50
                ? null
                : () => setState(() {
                    offset += 50;
                    reload();
                  }),
            child: const Text('Next'),
          ),
        ],
      ),
    ],
  );
  Widget audit(Json d) => Column(
    children: List<Json>.from(d['items'] ?? [])
        .map(
          (a) => Card(
            child: ListTile(
              title: Text(a['action']),
              subtitle: SelectableText(
                'Administrator: ${a['administrator_id'] ?? 'Trusted bootstrap'}\nTarget: ${a['target_id'] ?? '—'}\n${a['created_at']}\n${a['details']}',
              ),
            ),
          ),
        )
        .toList(),
  );
  Widget management(Json d) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Platform announcement',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 12),
      TextField(
        controller: announcement,
        maxLength: 500,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'Announcement to active members',
        ),
      ),
      FilledButton(
        onPressed: busy
            ? null
            : () => act('announcement', {'text': announcement.text.trim()}),
        child: const Text('Publish announcement'),
      ),
      const SizedBox(height: 28),
      Text(
        'Selected platform settings',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      TextField(
        controller: setting,
        maxLength: 1000,
        decoration: const InputDecoration(labelText: 'Maintenance notice'),
      ),
      OutlinedButton(
        onPressed: busy
            ? null
            : () => act('configuration', {
                'key': 'maintenance_notice',
                'value': setting.text.trim(),
              }),
        child: const Text('Save notice'),
      ),
      const SizedBox(height: 28),
      Text('Operational queues', style: Theme.of(context).textTheme.titleLarge),
      Text(
        'Push jobs pending: ${d['pendingPush']}\nMedia cleanup jobs pending: ${d['pendingCleanup']}',
      ),
      const Text(
        'Queue depth is not a health guarantee. Provider monitoring and worker scheduling must be configured by the operator.',
      ),
    ],
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('VYBELLA Administration'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: () => setState(reload),
          icon: const VIcon('repost'),
        ),
      ],
    ),
    body: FutureBuilder<bool>(
      future: authorization,
      builder: (context, a) {
        if (a.hasError)
          return EmptyState('Access unavailable', friendlyError(a.error!));
        if (!a.hasData) return const SingleChildScrollView(child: Skeleton());
        if (a.data != true)
          return const EmptyState(
            'Administrator access only',
            'Your ordinary social account remains available.',
          );
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Brand(size: 36),
                const SizedBox(height: 16),
                const Text(
                  'One platform. Your community.\nFounder management without losing your social experience.',
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(
                    5,
                    (i) => ChoiceChip(
                      label: Text(
                        [
                          'Overview',
                          'Users',
                          'Reports',
                          'Audit log',
                          'Platform',
                        ][i],
                      ),
                      selected: section == i,
                      onSelected: (_) => setState(() {
                        section = i;
                        offset = 0;
                        reload();
                      }),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                FutureBuilder<Json>(
                  future: request,
                  builder: (context, s) {
                    if (s.hasError)
                      return EmptyState(
                        'Could not load administration',
                        friendlyError(s.error!),
                      );
                    if (!s.hasData) return const Skeleton();
                    return [
                      overview,
                      users,
                      reports,
                      audit,
                      management,
                    ][section](s.data!);
                  },
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
