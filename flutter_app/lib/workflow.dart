part of 'main.dart';

class _WorkflowDialog extends StatefulWidget {
  final Json data;
  final Json? member;
  final bool settings;
  const _WorkflowDialog(this.data, {this.member, this.settings = false});
  @override
  State<_WorkflowDialog> createState() => _WorkflowDialogState();
}

class _WorkflowDialogState extends State<_WorkflowDialog> {
  late final Json values =
      widget.settings
            ? Json.from(widget.data['settings'])
            : {
                'name': '',
                'role': 'Team Member',
                'active': true,
                ...?widget.member,
              }
        ..remove('id')
        ..remove('enrolled');
  final zone = TextEditingController();
  @override
  void dispose() {
    zone.dispose();
    super.dispose();
  }

  bool busy = false;
  String? error;
  Future<void> save() async {
    if (widget.settings) {
      values['timezone'] = zone.text.trim();
      if (!(widget.data['timezones'] as List).contains(values['timezone'])) {
        setState(() => error = 'Choose a timezone from the list.');
        return;
      }
      final int days = values['stale_days'] ?? 0;
      if (days < 1 || days > 365) {
        setState(() => error = 'Enter a threshold from 1 to 365 days.');
        return;
      }
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (widget.settings) {
        await api.put('/settings', data: values);
      } else if (widget.member == null) {
        await api.post('/team', data: values);
      } else {
        await api.put('/team/${widget.member!['id']}', data: values);
      }
      if (mounted) Navigator.pop(context, true);
    } on DioException catch (e) {
      final body = e.response?.data;
      if (mounted) {
        setState(() {
          busy = false;
          error = body is Json && body['detail'] is String
              ? body['detail']
              : 'Check your entries and connection, then try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.all(12),
    scrollable: true,
    title: Text(
      widget.settings
          ? 'Workflow settings'
          : widget.member == null
          ? 'Add member'
          : 'Edit member',
    ),
    content: SizedBox(
      width: 430,
      child: AbsorbPointer(
        absorbing: busy,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.settings) ...[
              DropdownMenu<String>(
                expandedInsets: EdgeInsets.zero,
                controller: zone,
                initialSelection: values['timezone'],
                label: const Text('Reporting timezone'),
                enableFilter: true,
                requestFocusOnTap: true,
                menuHeight: 250,
                dropdownMenuEntries: [
                  for (final String zone in widget.data['timezones'])
                    DropdownMenuEntry(value: zone, label: zone),
                ],
                onSelected: (v) => values['timezone'] = v,
              ),
              _gap,
              TextFormField(
                initialValue: values['stale_days'].toString(),
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Days before a task is stale',
                  helperText: '1 to 365 days since the last change',
                ),
                onChanged: (v) => values['stale_days'] = int.tryParse(v),
              ),
              _gap,
              TextFormField(
                initialValue: (values['extra_categories'] as List).join('\n'),
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Custom work categories',
                  helperText: 'One per line, added to the default list.',
                  helperMaxLines: 2,
                ),
                onChanged: (v) => values['extra_categories'] = v
                    .split('\n')
                    .map((s) => s.trim())
                    .where((s) => s.isNotEmpty)
                    .toList(),
              ),
            ] else ...[
              TextFormField(
                initialValue: values['name'],
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'Member name'),
                onChanged: (v) => values['name'] = v,
              ),
              _gap,
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: values['role'],
                decoration: const InputDecoration(labelText: 'Role'),
                items: [
                  for (final String role in widget.data['roles'])
                    DropdownMenuItem(value: role, child: Text(role)),
                ],
                onChanged: (v) => values['role'] = v,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active'),
                value: values['active'],
                onChanged: (v) => setState(() => values['active'] = v),
              ),
              Text(
                widget.data['demo'] == true
                    ? 'Active members appear in the local demo role picker.'
                    : 'Save the member, then use Invite to give them access.',
                style: _caption,
              ),
            ],
            if (error != null)
              Text(error!, style: const TextStyle(color: accent)),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: busy ? null : save, child: const Text('Save')),
    ],
  );
}

extension _WorkflowPages on _WorkspaceState {
  Future<void> manage({Json? member, bool settings = false}) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _WorkflowDialog(data, member: member, settings: settings),
    );
    if (saved == true && mounted) await refresh();
  }

  Widget teamPage() {
    final admin = data['team'] != null;
    final List people = data['team'] ?? data['assignees'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 12,
          children: [
            Text(admin ? 'Team members' : 'Task assignees', style: _title),
            if (admin)
              FilledButton.icon(
                onPressed: () => manage(),
                icon: const Icon(Icons.person_add_alt),
                label: const Text('Add member'),
              ),
          ],
        ),
        _gap,
        for (final m in people) ...[
          _panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: line,
                      foregroundColor: ink,
                      child: Text(
                        (m['name'] as String).characters.first.toUpperCase(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            m['name'],
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          if (admin) Text(m['role'], style: _caption),
                          if (m['active'] == false) _tag('Inactive'),
                        ],
                      ),
                    ),
                    if (admin && m['id'] != user['id'])
                      IconButton(
                        tooltip: 'Edit ${m['name']}',
                        onPressed: () => manage(member: m),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _tag(
                      "${(data['startups'] as List).where((s) => s['owner'] == m['id']).length} startups",
                      muted,
                    ),
                    _tag(
                      "${(data['tasks'] as List).where((t) => t['assignee'] == m['id'] && openWork(t)).length} open tasks",
                      muted,
                    ),
                    if (m['id'] == user['id']) _tag('You'),
                    if (admin && data['demo'] == false && m['enrolled'] == true)
                      _tag('Registered', Colors.tealAccent),
                  ],
                ),
                if (admin &&
                    data['demo'] == false &&
                    m['active'] == true &&
                    m['enrolled'] == false)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => inviteMember(context, m),
                      icon: const Icon(Icons.mail_outline),
                      label: const Text('Invite member'),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget settingsPage() {
    final config = data['settings'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text("${user['name']} · ${user['role']}", style: _caption),
        _gap,
        _panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Team workflow', style: _title),
              _gap,
              const Text('Reporting timezone', style: _caption),
              Text(config?['timezone'] ?? 'Asia/Kolkata'),
              _gap,
              const Text('Stale task threshold', style: _caption),
              Text("${config?['stale_days'] ?? 14} days"),
              if (config != null) ...[
                _gap,
                const Text('Custom work categories', style: _caption),
                Text(
                  (config['extra_categories'] as List).isEmpty
                      ? 'None'
                      : config['extra_categories'].join(', '),
                ),
              ],
              if (data['team'] != null) ...[
                _gap,
                FilledButton.icon(
                  onPressed: () => manage(settings: true),
                  icon: const Icon(Icons.tune),
                  label: const Text('Edit settings'),
                ),
              ],
            ],
          ),
        ),
        if (data['admin_history'] != null) ...[
          _gap,
          _panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Recent admin activity', style: _title),
                if (data['admin_history'].isEmpty)
                  const Text('No changes yet.', style: _caption),
                for (final e in data['admin_history']) ...[
                  const Divider(height: 24),
                  Text(e['summary']),
                  Text("${e['name']} · ${e['at']}", style: _caption),
                ],
              ],
            ),
          ),
        ],
        _gap,
        if (data['demo'] == false && user['has_password'] != false)
          OutlinedButton.icon(
            icon: const Icon(Icons.lock_outline),
            label: const Text('Change password'),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const _PasswordDialog(),
            ),
          ),
        TextButton(onPressed: widget.logout, child: const Text('Sign out')),
      ],
    );
  }
}

class _StartupActivity extends StatefulWidget {
  final String id;
  const _StartupActivity(this.id, {super.key});
  @override
  State<_StartupActivity> createState() => _StartupActivityState();
}

class _StartupActivityState extends State<_StartupActivity> {
  Future<List>? events;
  Future<List> fetch() async =>
      (await api.get<List>('/startups/${widget.id}/history')).data!;
  @override
  Widget build(BuildContext context) => _panel(
    ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('Activity history', style: _title),
      onExpansionChanged: (expanded) {
        if (expanded) setState(() => events ??= fetch());
      },
      children: [
        FutureBuilder<List>(
          future: events,
          builder: (_, snapshot) {
            if (snapshot.hasError) {
              return TextButton(
                onPressed: () => setState(() => events = fetch()),
                child: const Text('Retry history'),
              );
            }
            if (!snapshot.hasData) return const LinearProgressIndicator();
            if (snapshot.data!.isEmpty) {
              return const Text('No activity recorded.');
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final e in snapshot.data!) ...[
                  const Divider(height: 20),
                  Text(
                    "${e['task_id'] ?? 'Profile'} · ${e['status']}",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text("${e['actor_name']} · ${e['at']}", style: _caption),
                  const SizedBox(height: 6),
                  Text(
                    (e['fields'] as List)
                        .map((f) => _taskFields[f] ?? f.replaceAll('_', ' '))
                        .join(' · '),
                  ),
                  if (e['verification'] != null)
                    Text(e['verification'], style: _caption),
                ],
              ],
            );
          },
        ),
      ],
    ),
  );
}
