part of 'main.dart';

/// A dedicated route shared by search, portfolio charts, task links and the registry.
class StartupPage extends StatefulWidget {
  final String id;
  final Json initial;
  final Future<Json?> Function() reload;
  const StartupPage({
    super.key,
    required this.id,
    required this.initial,
    required this.reload,
  });

  @override
  State<StartupPage> createState() => _StartupPageState();
}

class _StartupPageState extends State<StartupPage> {
  late Json data = widget.initial;
  Json get startup => (data['startups'] as List).cast<Json>().firstWhere(
    (s) => s['id'] == widget.id,
  );
  List<Json> get tasks => (data['tasks'] as List)
      .cast<Json>()
      .where((t) => t['startup_id'] == widget.id)
      .toList();
  int tab = 0;
  int revision = 0;
  bool refreshing = false;
  Future<_Report>? report;

  void retry() => setState(() => report = _loadReport(widget.id));

  Future<void> refresh() async {
    if (refreshing) return;
    setState(() => refreshing = true);
    final updated = await widget.reload();
    if (!mounted) return;
    setState(() {
      if (updated != null) data = updated;
      report = null;
      revision++;
      if (tab == 3 && startup['editable'] != true) tab = 2;
      refreshing = false;
    });
  }

  Future<void> modify({bool profile = false, Json? task}) async {
    final saved = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => profile
          ? Editor(data: data, row: startup)
          : TaskEditor(data: data, startup: startup, task: task),
    );
    if (saved == null || !mounted) return;
    await refresh();
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$saved saved')));
    }
  }

  Widget info(String label, String? value) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            color: muted,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        SelectableText(
          value == null || value.isEmpty ? 'Not recorded' : value,
          style: const TextStyle(fontSize: 15, height: 1.4),
        ),
      ],
    ),
  );

  Widget overview(Json s) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Venture overview', style: _title),
            info('Problem statement', s['problem']),
            info('Solution', s['solution']),
            info('Support required', s['support']),
          ],
        ),
      ),
      _gap,
      _panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Founder and ownership', style: _title),
            info('Founder', s['founder']),
            if (s.containsKey('contact')) info('Founder contact', s['contact']),
            info('Department / year', s['department']),
            info('Record owner', s['owner_name']),
            for (final item in [
              ('created_at', 'Date added'),
              ('updated_at', 'Last updated'),
            ])
              if (s[item.$1] != null)
                info(
                  item.$2,
                  _dateLabel(
                    s[item.$1 == 'created_at'
                            ? 'registered_on'
                            : 'updated_on'] ??
                        s[item.$1],
                  ),
                ),
          ],
        ),
      ),
      _gap,
      _StartupActivity(widget.id, key: ValueKey(revision)),
    ],
  );

  Widget linked(List<Json> records) => _panel(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Linked tasks (${records.length})', style: _title),
            if (data['can_add_tasks'] == true)
              FilledButton.icon(
                onPressed: refreshing ? null : () => modify(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add task'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (records.isEmpty)
          const Text('No tasks linked yet.', style: _caption)
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final state in data['task_statuses'])
                if (records.any((t) => t['status'] == state))
                  _tag(
                    '$state · ${records.where((t) => t['status'] == state).length}',
                    muted,
                  ),
            ],
          ),
        for (final t in records) ...[
          const Divider(height: 20),
          _taskTile(t, () => modify(task: t), showStartup: false),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = startup, records = tasks;
    final wide = MediaQuery.sizeOf(context).width >= 940;
    final editable = s['editable'] == true;
    final deck = _PitchDeck(key: ValueKey(revision), id: widget.id);
    if ((wide && tab != 3) || tab == 2) {
      report ??= _loadReport(widget.id);
    }
    final preview = report == null
        ? const SizedBox.shrink()
        : _ReportPanel(
            key: ObjectKey(report),
            future: report!,
            id: widget.id,
            retry: retry,
          );
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: const Text(
          'Startup details',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            onPressed: refreshing ? null : refresh,
            tooltip: 'Refresh startup',
            icon: const Icon(Icons.refresh),
          ),
          if (s['editable'] == true)
            IconButton(
              onPressed: refreshing ? null : () => modify(profile: true),
              tooltip: 'Edit profile',
              icon: const Icon(Icons.edit_outlined),
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              wide ? 32 : 14,
              12,
              wide ? 32 : 14,
              36,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SelectableText(
                      widget.id,
                      style: const TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (s['is_sample'] == true) _tag('Sample', muted),
                  ],
                ),
                const SizedBox(height: 8),
                SelectableText(
                  s['name'],
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 32,
                    letterSpacing: -.8,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 7,
                  children: [
                    _tag(s['status']),
                    _tag(s['stage'], muted),
                    if (s['verification'] != null)
                      _tag(
                        s['verification'],
                        s['verification'] == 'Verified'
                            ? Colors.tealAccent.shade100
                            : muted,
                      ),
                  ],
                ),
                _gap,
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 10,
                        child: Column(
                          children: [overview(s), _gap, linked(records)],
                        ),
                      ),
                      const SizedBox(width: 22),
                      Expanded(
                        flex: 11,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (editable) ...[
                              SegmentedButton<int>(
                                segments: const [
                                  ButtonSegment(
                                    value: 2,
                                    label: Text('PDF preview'),
                                  ),
                                  ButtonSegment(
                                    value: 3,
                                    label: Text('Pitch deck'),
                                  ),
                                ],
                                selected: {tab == 3 ? 3 : 2},
                                onSelectionChanged: (v) =>
                                    setState(() => tab = v.first),
                              ),
                              _gap,
                            ],
                            if (editable && tab == 3) deck else preview,
                          ],
                        ),
                      ),
                    ],
                  )
                else ...[
                  Row(
                    children: [
                      for (final (index, label) in [
                        'Overview',
                        'Tasks (${records.length})',
                        'PDF preview',
                        if (editable) 'Pitch deck',
                      ].indexed)
                        Expanded(
                          child: Semantics(
                            selected: tab == index,
                            child: InkWell(
                              onTap: () => setState(() => tab = index),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                  horizontal: 3,
                                ),
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      width: 2,
                                      color: tab == index ? accent : line,
                                    ),
                                  ),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    label,
                                    style: TextStyle(
                                      color: tab == index ? accent : ink,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  _gap,
                  switch (tab) {
                    0 => overview(s),
                    1 => linked(records),
                    3 when editable => deck,
                    _ => preview,
                  },
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
