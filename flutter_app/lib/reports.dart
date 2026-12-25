part of 'main.dart';

class _Reports extends StatefulWidget {
  final Json data;
  final ValueChanged<Json> profile, task;
  final ValueChanged<String> stage, queue;
  const _Reports({
    required this.data,
    required this.profile,
    required this.task,
    required this.stage,
    required this.queue,
  });
  @override
  State<_Reports> createState() => _ReportsState();
}

class _ReportsState extends State<_Reports> {
  int tab = 0;
  late DateTime month = DateTime.parse(widget.data['today']);
  String get period => month.toIso8601String().substring(0, 7);
  Future<Json>? report;
  Future<Json> load() async => (await api.get<Json>(
    '/reports/monthly',
    queryParameters: {'month': period},
  )).data!;
  @override
  void didUpdateWidget(_Reports old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) report = null;
  }

  void shift(int delta) => setState(() {
    month = DateTime(month.year, month.month + delta);
    report = null;
  });
  Future<void> export() async {
    final selected = period;
    try {
      final result = await api.get<List<int>>(
        '/reports/monthly.csv',
        queryParameters: {'month': selected},
        options: Options(responseType: ResponseType.bytes),
      );
      downloadFile(
        Uint8List.fromList(result.data!),
        'EIDC-$selected.csv',
        'text/csv;charset=utf-8',
      );
    } on DioException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Export failed. Check your access and retry.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Portfolio(widget.data);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final (i, label) in [
              'Weekly review',
              'Monthly report',
              'Portfolio',
            ].indexed)
              ChoiceChip(
                showCheckmark: false,
                label: Text(label),
                selected: tab == i,
                onSelected: (_) => setState(() => tab = i),
              ),
          ],
        ),
        _gap,
        if (tab == 0)
          weekly(p)
        else if (tab == 1)
          monthly(p)
        else
          _PortfolioPanel(p, widget.stage, widget.profile),
      ],
    );
  }

  Widget weekly(Portfolio p) {
    final missing = p.needsAction;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text("Open work · ${_dateLabel(widget.data['today'])}", style: _title),
        const SizedBox(height: 6),
        const Text(
          'Due soon includes today through the next seven days. A task can appear in several queues.',
          style: _caption,
        ),
        _gap,
        LayoutBuilder(
          builder: (_, box) {
            final n = box.maxWidth >= 810
                ? 3
                : box.maxWidth >= 460
                ? 2
                : 1;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final view in [
                  'Overdue',
                  'Due soon',
                  'Waiting',
                  'Follow-up due',
                  'Blocked',
                  'Stale',
                ])
                  SizedBox(
                    width: (box.maxWidth - 12 * (n - 1)) / n,
                    child: _panel(
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              view,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            '${p.work(view).length}',
                            style: _title.copyWith(
                              color: ['Blocked', 'Overdue'].contains(view)
                                  ? accent
                                  : ink,
                            ),
                          ),
                          const Icon(Icons.chevron_right, color: muted),
                        ],
                      ),
                      tap: () => widget.queue(view),
                    ),
                  ),
              ],
            );
          },
        ),
        _gap,
        _panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('No open task (${missing.length})', style: _title),
              const SizedBox(height: 6),
              const Text(
                'Excludes incubated, referred, closed and on-hold startups. Open a profile to assign work.',
                style: _caption,
              ),
              if (missing.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 18),
                  child: Text('All active startups have open work.'),
                ),
              for (final s in missing) ...[
                const Divider(height: 20),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s['name']),
                  subtitle: Text("${s['owner_name']} · ${s['status']}"),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => widget.profile(s),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget monthly(Portfolio p) {
    final labels = MaterialLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 8,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Previous month',
                  onPressed: () => shift(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Flexible(
                  child: Text(labels.formatMonthYear(month), style: _title),
                ),
                IconButton(
                  tooltip: 'Next month',
                  onPressed:
                      period.compareTo(widget.data['today'].substring(0, 7)) < 0
                      ? () => shift(1)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            if (widget.data['user']['role'] == 'Administrator')
              OutlinedButton.icon(
                onPressed: export,
                icon: const Icon(Icons.download),
                label: const Text('Export CSV'),
              ),
          ],
        ),
        _gap,
        FutureBuilder<Json>(
          future: report ??= load(),
          builder: (_, snap) {
            if (snap.hasError) {
              return TextButton(
                onPressed: () => shift(0),
                child: const Text('Retry monthly report'),
              );
            }
            if (snap.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            final data = snap.requireData;
            final groups = data['groups'] as Json;
            final records = {
              for (final row in [...p.tasks, ...p.startups]) row['id']: row,
            };
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  "Reported in ${data['timezone']}. Expand a metric to see its records. Owners and categories reflect current assignments.",
                  style: _caption,
                ),
                _gap,
                for (final current in [false, true]) ...[
                  if (current) ...[
                    Text(
                      "Live snapshot · ${_dateLabel(data['today'])}",
                      style: _title,
                    ),
                    _gap,
                  ],
                  for (final group in groups.entries.where(
                    (e) => e.key.startsWith('Current ') == current,
                  )) ...[
                    _panel(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(group.key, style: _title),
                          for (final entry in (group.value as Json).entries)
                            ExpansionTile(
                              tilePadding: EdgeInsets.zero,
                              enabled: entry.value.isNotEmpty,
                              title: Text(entry.key),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${entry.value.length}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Icon(
                                    entry.value.isEmpty
                                        ? Icons.remove
                                        : Icons.expand_more,
                                    size: 20,
                                    color: muted,
                                  ),
                                ],
                              ),
                              children: [
                                for (final id in entry.value)
                                  if (records[id] case final Json row)
                                    ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        row['description'] ?? row['name'],
                                      ),
                                      subtitle: Text(id),
                                      onTap: () => row.containsKey('startup_id')
                                          ? widget.task(row)
                                          : widget.profile(row),
                                    )
                                  else
                                    Text(
                                      '$id · Refresh the workspace for details',
                                    ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    _gap,
                  ],
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}
