part of 'main.dart';

const _flagNames = {
  'overdue': 'Overdue',
  'due_soon': 'Due soon',
  'waiting_follow_up_due': 'Follow-up due',
  'stale': 'Stale',
};
const _taskFields = {
  'description': 'Work description',
  'category': 'Work category',
  'assignee': 'Assigned to',
  'priority': 'Priority',
  'status': 'Status',
  'next_action': 'Next action',
  'deadline': 'Deadline',
  'unscheduled_reason': 'Unscheduled reason',
  'waiting_on': 'Waiting on',
  'follow_up': 'Follow-up date',
  'remarks': 'Remarks / blocker',
  'completed_date': 'Completed date',
  'cancellation_reason': 'Cancellation reason',
  'current_update': 'Current update',
  'start_date': 'Start date',
  'progress_level': 'Incubation progress level',
};
String _dateLabel(String value) {
  final date = DateTime.parse(value);
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}

Widget _tag(String text, [Color color = accent]) => Container(
  decoration: BoxDecoration(
    color: color.withValues(alpha: .09),
    borderRadius: BorderRadius.circular(8),
  ),
  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
  child: Text(
    text,
    style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600),
  ),
);
Widget _taskTile(Json task, VoidCallback open, {bool showStartup = true}) {
  final deadline = task['deadline'];
  final critical = ['Urgent', 'High'].contains(task['priority']);
  return Material(
    color: surface,
    borderRadius: BorderRadius.circular(14),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 5,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  task['id'],
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
                if (task['is_sample'] == true) _tag('Sample', muted),
                _tag(
                  task['status'],
                  task['status'] == 'Completed' ? Colors.teal.shade300 : accent,
                ),
                _tag(
                  task['priority'],
                  critical ? Colors.deepOrange.shade300 : muted,
                ),
                for (final flag in _flagNames.entries)
                  if (task['flags'][flag.key] == true)
                    _tag(
                      flag.value,
                      flag.key == 'overdue'
                          ? Colors.red.shade300
                          : Colors.amber.shade300,
                    ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    task['description'],
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 17,
                      color: ink,
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right, color: muted),
              ],
            ),
            if (showStartup)
              Text(
                "${task['startup_name']} · ${task['startup_id']}",
                style: const TextStyle(color: accent),
              ),
            const SizedBox(height: 7),
            Text(
              [
                task['assignee_name'],
                task['category'],
                deadline == null
                    ? 'Unscheduled'
                    : 'Due ${_dateLabel(deadline)}',
              ].join('  ·  '),
              style: const TextStyle(color: muted, height: 1.45),
            ),
            if (task['status'] == 'Waiting')
              Text(
                "Waiting on ${task['waiting_on']}${task['follow_up'] == null ? '' : ' · Follow up ${_dateLabel(task['follow_up'])}'}",
              ),
            if (task['status'] == 'Blocked') Text(task['remarks']),
            if (!['Completed', 'Cancelled'].contains(task['status']))
              Text("Next: ${task['next_action']}"),
          ],
        ),
      ),
    ),
  );
}

class TaskBoard extends StatefulWidget {
  final Json data;
  final String initialView;
  final VoidCallback refresh, register;
  final void Function(Json?) open;
  const TaskBoard({
    super.key,
    required this.data,
    required this.refresh,
    this.initialView = 'All tasks',
    required this.register,
    required this.open,
  });
  @override
  State<TaskBoard> createState() => _TaskBoardState();
}

class _TaskBoardState extends State<TaskBoard> {
  String query = '';
  late String view = widget.initialView;
  final filters = <String, String>{};
  DateTimeRange? range;
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  bool matches(Json t) {
    if (![
      t['id'],
      t['startup_id'],
      t['startup_name'],
      t['description'],
      t['assignee_name'],
      t['category'],
      t['next_action'],
    ].join(' ').toLowerCase().contains(query)) {
      return false;
    }
    if (filters.entries.any((e) => t[e.key].toString() != e.value)) {
      return false;
    }
    if (range != null) {
      if (t['deadline'] == null) return false;
      final d = DateTime.parse(t['deadline']);
      if (d.isBefore(range!.start) || d.isAfter(range!.end)) return false;
    }
    return inTaskView(t, view, widget.data['user']['id']);
  }

  Widget filter(String key, String label, Map<String, String> items) =>
      SizedBox(
        width: 220,
        child: DropdownButtonFormField<String>(
          key: ValueKey((key, filters[key])),
          initialValue: filters[key] ?? '',
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [
            const DropdownMenuItem(value: '', child: Text('All')),
            for (final e in items.entries)
              DropdownMenuItem(
                value: e.key,
                child: Text(e.value, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() {
            if (v == '') {
              filters.remove(key);
            } else {
              filters[key] = v!;
            }
          }),
        ),
      );
  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final rows = (d['tasks'] as List).cast<Json>().where(matches).toList();
    final empty = d['startups'].isEmpty;
    final canRegister = [
      'Administrator',
      'Record Owner',
    ].contains(d['user']['role']);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1160),
        child: ListView.builder(
          padding: EdgeInsets.all(
            MediaQuery.sizeOf(context).width > 740 ? 32 : 16,
          ),
          itemCount: rows.length + 1,
          itemBuilder: (context, index) {
            if (index > 0) {
              final task = rows[index - 1];
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _taskTile(task, () => widget.open(task)),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    Text(
                      'Tasks (${rows.length})',
                      style: const TextStyle(
                        fontSize: 27,
                        color: ink,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (d['can_add_tasks'] && !empty)
                      FilledButton.icon(
                        onPressed: () => widget.open(null),
                        icon: const Icon(Icons.add),
                        label: const Text('Add task'),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: search,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Search tasks or startups',
                    suffixIcon: IconButton(
                      onPressed: widget.refresh,
                      tooltip: 'Refresh tasks',
                      icon: const Icon(Icons.refresh),
                    ),
                  ),
                  onChanged: (v) =>
                      setState(() => query = v.trim().toLowerCase()),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 190,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey(view),
                        initialValue: view,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'View'),
                        items: choices([
                          'All tasks',
                          'My tasks',
                          'Open',
                          ..._flagNames.values,
                          ...d['task_statuses'],
                        ]),
                        onChanged: (v) => setState(() => view = v!),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        filters.clear();
                        view = 'All tasks';
                        range = null;
                        query = '';
                        search.clear();
                      }),
                      icon: const Icon(Icons.clear_all),
                      label: const Text('Clear'),
                    ),
                  ],
                ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  leading: const Icon(Icons.tune),
                  title: Text(
                    'Filters (${filters.length + (range == null ? 0 : 1)})',
                  ),
                  childrenPadding: const EdgeInsets.only(bottom: 12),
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 14,
                      children: [
                        filter('startup_id', 'Startup', {
                          for (final s in d['startups'])
                            s['id']: "${s['name']} · ${s['id']}",
                        }),
                        filter('assignee', 'Assigned to', {
                          for (final m in d['assignees'])
                            m['id'].toString(): m['name'],
                        }),
                        for (final item in [
                          ('priority', 'Priority', 'priorities'),
                          ('category', 'Category', 'categories'),
                          ('status', 'Status', 'task_statuses'),
                        ])
                          filter(item.$1, item.$2, {
                            for (final v in d[item.$3]) v: v,
                          }),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final r = await showDateRangePicker(
                              context: context,
                              firstDate: DateTime(1900),
                              lastDate: DateTime(2200),
                              initialDateRange: range,
                            );
                            if (mounted && r != null) setState(() => range = r);
                          },
                          icon: const Icon(Icons.calendar_month),
                          label: Text(
                            range == null
                                ? 'Deadline range'
                                : '${range!.start.toString().split(" ")[0]} – ${range!.end.toString().split(" ")[0]}',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (rows.isEmpty)
                  Card(
                    color: surface,
                    child: Padding(
                      padding: const EdgeInsets.all(26),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.assignment_outlined,
                            size: 38,
                            color: accent,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            empty
                                ? 'Register a startup before adding tasks.'
                                : d['tasks'].isEmpty
                                ? 'No tasks yet.'
                                : 'No tasks match these filters.',
                            textAlign: TextAlign.center,
                          ),
                          if (empty && canRegister)
                            TextButton(
                              onPressed: widget.register,
                              child: const Text('Add startup'),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class TaskEditor extends StatefulWidget {
  final Json data;
  final Json? startup, task;
  const TaskEditor({super.key, required this.data, this.startup, this.task});
  @override
  State<TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends State<TaskEditor> {
  Json get d => widget.data;
  Json? get row => widget.task;
  late bool editing = row == null;
  late final Json v = {
    'startup_id': widget.startup?['id'],
    'assignee': d['user']['id'],
    'status': 'Not Started',
    'priority': 'Medium',
    if (row != null)
      for (final k in ['startup_id', 'version', ..._taskFields.keys])
        k: row![k],
  };
  late final history = row == null
      ? null
      : api
            .get("/tasks/${row!['id']}/history")
            .then<List>((r) => r.data)
            .catchError((_) => <dynamic>[]);
  bool saving = false;
  String? error;
  late bool unscheduled = (v['unscheduled_reason'] ?? '').isNotEmpty;
  final form = GlobalKey<FormState>();
  bool get active => !['Completed', 'Cancelled'].contains(v['status']);
  bool get manage =>
      d['user']['role'] == 'Administrator' ||
      (d['user']['role'] == 'Record Owner' &&
          (d['startups'] as List).any(
            (s) => s['id'] == v['startup_id'] && s['owner'] == d['user']['id'],
          ));
  Widget field(String k, {bool required = false, int lines = 1}) =>
      TextFormField(
        key: ValueKey(k),
        initialValue: v[k],
        maxLength: k == 'description' ? 500 : 4000,
        maxLines: lines,
        decoration: InputDecoration(labelText: _taskFields[k], counterText: ''),
        validator: (s) =>
            required && (s ?? '').trim().isEmpty ? 'Required' : null,
        onChanged: (s) => v[k] = s,
      );
  Widget dropdown(
    String k,
    Map<dynamic, String> values, {
    bool locked = false,
  }) => DropdownButtonFormField<dynamic>(
    key: ValueKey((k, v[k])),
    initialValue: v[k],
    isExpanded: true,
    decoration: InputDecoration(labelText: _taskFields[k] ?? 'Startup'),
    items: [
      for (final e in values.entries)
        DropdownMenuItem<dynamic>(
          value: e.key,
          child: Text(e.value, overflow: TextOverflow.ellipsis),
        ),
    ],
    validator: (s) => s == null ? 'Required' : null,
    onChanged: locked
        ? null
        : (s) => setState(() {
            v[k] = s;

            if (k == 'status' && s == 'Completed') {
              v['completed_date'] ??= d['today'];
            }
          }),
  );
  Widget startupPicker() => FormField<String>(
    validator: (id) => id == null ? 'Select a startup' : null,
    builder: (state) {
      final selected = (d['startups'] as List)
          .where((s) => s['id'] == state.value)
          .firstOrNull;
      return InkWell(
        onTap: () async {
          String query = '';
          final id = await showDialog<String>(
            context: context,
            builder: (ctx) => StatefulBuilder(
              builder: (ctx, update) {
                final rows = (d['startups'] as List)
                    .where(
                      (s) => "${s['name']} ${s['id']}".toLowerCase().contains(
                        query,
                      ),
                    )
                    .toList();
                return AlertDialog(
                  insetPadding: const EdgeInsets.all(12),
                  title: const Text('Choose startup'),
                  content: SizedBox(
                    width: 420,
                    height: 350,
                    child: Column(
                      children: [
                        TextField(
                          autofocus: true,
                          decoration: const InputDecoration(
                            hintText: 'Startup name or ID',
                          ),
                          onChanged: (v) =>
                              update(() => query = v.trim().toLowerCase()),
                        ),
                        if (rows.isEmpty) const Text('No matching startups.'),
                        Expanded(
                          child: ListView.builder(
                            itemCount: rows.length,
                            itemBuilder: (_, i) => ListTile(
                              title: Text(rows[i]['name']),
                              subtitle: Text(rows[i]['id']),
                              onTap: () => Navigator.pop(ctx, rows[i]['id']),
                            ),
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
                  ],
                );
              },
            ),
          );
          if (!mounted || id == null) return;
          state.didChange(id);
          setState(() {
            v['startup_id'] = id;
            if (!manage) v['assignee'] = d['user']['id'];
          });
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: 'Startup',
            suffixIcon: const Icon(Icons.search),
            errorText: state.errorText,
          ),
          child: Text(
            selected == null
                ? 'Choose startup'
                : "${selected['name']} · ${selected['id']}",
          ),
        ),
      );
    },
  );
  Widget day(String k) => InputDecorator(
    decoration: InputDecoration(
      labelText: _taskFields[k],
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
    ),
    child: Row(
      children: [
        Expanded(
          child: TextButton.icon(
            onPressed: () async {
              final value = await showDatePicker(
                context: context,
                initialDate: DateTime.parse(v[k] ?? d['today']),
                firstDate: DateTime(1900),
                lastDate: k == 'completed_date'
                    ? DateTime.parse(d['today'])
                    : DateTime(2200),
              );
              if (mounted && value != null) {
                setState(() => v[k] = value.toIso8601String().substring(0, 10));
              }
            },
            icon: const Icon(Icons.event_outlined, size: 18),
            label: Text(v[k] ?? 'Select date'),
          ),
        ),
        if (v[k] != null)
          IconButton(
            tooltip: 'Clear date',
            onPressed: () => setState(() => v[k] = null),
            icon: const Icon(Icons.close, size: 16),
          ),
      ],
    ),
  );
  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    if (active && !unscheduled && v['deadline'] == null) {
      setState(() => error = 'Select a deadline or mark the task unscheduled.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    final payload = {
      ...v,
      if (unscheduled) 'deadline': null,
      if (!unscheduled) 'unscheduled_reason': '',
      if (v['status'] != 'Completed') 'completed_date': null,
      if (v['status'] != 'Cancelled') 'cancellation_reason': '',
    };
    try {
      final result = row == null
          ? await api.post('/tasks', data: payload)
          : await api.put("/tasks/${row!['id']}", data: payload);
      if (mounted) Navigator.pop(context, result.data['id']);
    } on DioException catch (e) {
      final data = e.response?.data;
      final detail = data is Map ? data['detail'] : null;
      if (mounted) {
        setState(() {
          saving = false;
          error = detail is String
              ? detail
              : 'Unable to save. Check the task fields and session.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = widget.startup != null || row != null;
    final startup = widget.startup ?? row;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 22),
      scrollable: true,
      title: Text(row == null ? 'Add task' : row!['id']),
      content: SizedBox(
        width: 530,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (locked)
              Text(
                "${startup!['startup_name'] ?? startup['name']} · ${v['startup_id']}",
                style: const TextStyle(
                  color: accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (editing)
              IgnorePointer(
                ignoring: saving,
                child: Form(
                  key: form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children:
                        [
                              if (!locked) startupPicker(),
                              field('description', required: true, lines: 2),
                              dropdown('assignee', {
                                if (row != null)
                                  row!['assignee']: row!['assignee_name'],
                                for (final m in d['assignees'])
                                  m['id']: m['name'],
                              }, locked: !manage),
                              dropdown('category', {
                                for (final c in d['categories']) c: c,
                              }),
                              dropdown('priority', {
                                for (final p in d['priorities']) p: p,
                              }),
                              dropdown('status', {
                                for (final s in d['task_statuses']) s: s,
                              }),
                              if (active) field('next_action', required: true),
                              if (v['status'] == 'Waiting')
                                field('waiting_on', required: true),
                              if (v['status'] == 'Completed')
                                day('completed_date'),
                              if (v['status'] == 'Cancelled')
                                field('cancellation_reason', required: true),
                              field(
                                'remarks',
                                required: v['status'] == 'Blocked',
                                lines: 2,
                              ),
                              if (!unscheduled) day('deadline'),
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                value: unscheduled,
                                onChanged: (b) =>
                                    setState(() => unscheduled = b!),
                                title: const Text('Intentionally unscheduled'),
                              ),
                              if (unscheduled)
                                field('unscheduled_reason', required: true),
                              day('follow_up'),
                              field('current_update', lines: 2),
                              day('start_date'),
                              field('progress_level'),
                            ]
                            .map(
                              (w) => Padding(
                                padding: const EdgeInsets.only(top: 15),
                                child: w,
                              ),
                            )
                            .toList(),
                  ),
                ),
              )
            else ...[
              for (final e in {
                ..._taskFields,
                'created_at': 'Created',
                'updated_at': 'Last updated',
              }.entries)
                if ((v[e.key] ?? row![e.key] ?? '').toString().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.value,
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                        SelectableText(
                          e.key == 'assignee'
                              ? row!['assignee_name']
                              : e.key.endsWith('_at')
                              ? _dateLabel(
                                  row![e.key.replaceAll('_at', '_on')] ??
                                      row![e.key],
                                )
                              : v[e.key].toString(),
                        ),
                      ],
                    ),
                  ),
              const Divider(),
              const Text(
                'Activity',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              FutureBuilder<List>(
                future: history,
                builder: (_, snap) {
                  if (!snap.hasData) return const LinearProgressIndicator();
                  if (snap.data!.isEmpty) {
                    return const Text('Activity unavailable');
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final e in snap.data!)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            [
                              "${_dateLabel(e['happened_on'] ?? e['happened_at'])} · ${e['actor_name']} · ${e['status']}",
                              if (e['current_update'] != '')
                                e['current_update'],
                              if (e['cancellation_reason'] != '')
                                e['cancellation_reason'],
                            ].join('\n'),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (error != null)
          Text(error!, style: const TextStyle(color: Colors.red)),
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: Text(editing ? 'Cancel' : 'Close'),
        ),
        if (editing)
          FilledButton(
            onPressed: saving ? null : save,
            child: Text(saving ? 'Saving…' : 'Save task'),
          )
        else if (row!['editable'])
          FilledButton(
            onPressed: () => setState(() => editing = true),
            child: const Text('Edit task'),
          ),
      ],
    );
  }
}
