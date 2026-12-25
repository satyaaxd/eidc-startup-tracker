part of 'main.dart';

const _title = TextStyle(
  color: ink,
  fontSize: 21,
  fontWeight: FontWeight.w700,
  letterSpacing: -.5,
);
const _caption = TextStyle(color: muted, fontSize: 14);
const _gap = SizedBox(height: 18);

Widget _panel(
  Widget content, {
  double inset = 18,
  VoidCallback? tap,
  Color background = surface,
}) => Material(
  color: background,
  clipBehavior: Clip.antiAlias,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
    side: const BorderSide(color: line),
  ),
  child: InkWell(
    onTap: tap,
    child: Padding(padding: EdgeInsets.all(inset), child: content),
  ),
);

class _Dashboard extends StatelessWidget {
  final Json data;
  final VoidCallback? addStartup, addTask;
  final ValueChanged<String> startupList, taskList;
  final ValueChanged<Json> profile, openTask;
  const _Dashboard({
    required this.data,
    required this.addStartup,
    required this.addTask,
    required this.startupList,
    required this.taskList,
    required this.profile,
    required this.openTask,
  });
  @override
  Widget build(BuildContext context) {
    final p = Portfolio(data);
    return LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxWidth < 700;
        final pad = compact ? 14.0 : 24.0;
        final width = box.maxWidth - pad * 2;
        final gap = compact ? 10.0 : 18.0;
        final columns = compact ? 2 : 4;
        final queue = _QueuePanel(
          p,
          taskList,
          openTask,
          profile,
          p.startups.isEmpty ? null : addTask,
        );
        final portfolio = _PortfolioPanel(p, startupList, profile);
        final actions = Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            if (addTask != null)
              Tooltip(
                message: p.startups.isEmpty
                    ? 'Register a startup first'
                    : 'Add task',
                child: OutlinedButton.icon(
                  onPressed: p.startups.isEmpty ? null : addTask,
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 12 : 22,
                    ),
                    foregroundColor: ink,
                    minimumSize: const Size(0, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.add, size: 20),
                  label: const Text('Add Task'),
                ),
              ),
            if (addStartup != null)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 22),
                ),
                onPressed: addStartup,
                icon: const Icon(Icons.add, size: 20),
                label: const Text('Add Startup'),
              ),
          ],
        );
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(pad, 8, pad, 26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Dashboard',
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1,
                        ),
                      ),
                      if (p.startups.any((s) => s['is_sample'] == true))
                        Text(
                          'Includes ${p.startups.where((s) => s['is_sample'] == true).length} sample startups',
                          style: _caption,
                        )
                      else if (!compact)
                        const Text(
                          'Incubation operations, tasks and portfolio overview.',
                          style: TextStyle(color: muted, fontSize: 16),
                        ),
                    ],
                  ),
                  actions,
                ],
              ),
              _gap,
              Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final m in <(String, int, IconData, VoidCallback)>[
                    (
                      'Total Startups',
                      p.startups.length,
                      Icons.apartment_outlined,
                      () => startupList('All statuses'),
                    ),
                    (
                      'Open Tasks',
                      p.work('Open').length,
                      Icons.assignment_turned_in_outlined,
                      () => taskList('Open'),
                    ),
                    (
                      'Overdue',
                      p.work('Overdue').length,
                      Icons.warning_amber_rounded,
                      () => taskList('Overdue'),
                    ),
                    (
                      'Due Soon',
                      p.work('Due soon').length,
                      Icons.calendar_today_outlined,
                      () => taskList('Due soon'),
                    ),
                  ])
                    SizedBox(
                      width: (width - gap * (columns - 1)) / columns,
                      child: _panel(
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.$1,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: compact ? 13 : 16,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${m.$2}',
                                    style: TextStyle(
                                      color: m.$1 == 'Overdue' ? accent : ink,
                                      fontWeight: FontWeight.w800,
                                      fontSize: compact ? 28 : 37,
                                      height: 1.14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              m.$3,
                              color: m.$1 == 'Overdue' ? accent : ink,
                              size: compact ? 21 : 30,
                            ),
                          ],
                        ),
                        tap: m.$4,
                        inset: compact ? 11 : 17,
                        background: const Color(0xff1e1f21),
                      ),
                    ),
                ],
              ),
              _gap,
              _Pipeline(p, startupList),
              _gap,
              if (width >= 940)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 55, child: queue),
                    const SizedBox(width: 18),
                    Expanded(flex: 45, child: portfolio),
                  ],
                )
              else ...[
                queue,
                _gap,
                portfolio,
              ],
            ],
          ),
        );
      },
    );
  }
}

class _Pipeline extends StatelessWidget {
  final Portfolio p;
  final ValueChanged<String> open;
  const _Pipeline(this.p, this.open);
  @override
  Widget build(BuildContext context) => _panel(
    LayoutBuilder(
      builder: (context, box) {
        final cols = box.maxWidth >= 740
            ? 6
            : box.maxWidth >= 350
            ? 3
            : 2;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Incubation Pipeline', style: _title),
                    if (cols == 6)
                      const Text(
                        'Startup journey from discovery to incubation.',
                        style: _caption,
                      ),
                  ],
                ),
                Wrap(
                  spacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Total: ${p.startups.length} startups',
                      style: _caption,
                    ),
                    for (final name in {'On Hold', ...p.other.keys})
                      ActionChip(
                        backgroundColor: const Color(0xff303134),
                        side: BorderSide.none,
                        avatar: name == 'On Hold'
                            ? const Icon(Icons.pause_circle_outline, size: 17)
                            : null,
                        label: Text('$name: ${p.other[name] ?? 0}'),
                        onPressed: () => open(name),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (int offset = 0; offset < 6; offset += cols)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    for (final (j, name)
                        in pipelineGroups.keys.skip(offset).take(cols).indexed)
                      Expanded(
                        child: Tooltip(
                          message: pipelineGroups[name]!.join(' · '),
                          child: ClipPath(
                            clipper: _Chevron(j == 0, j == cols - 1),
                            child: ColoredBox(
                              color: name == 'Incubated'
                                  ? accent
                                  : const Color(0xff55565a),
                              child: Padding(
                                padding: const EdgeInsets.all(1),
                                child: ClipPath(
                                  clipper: _Chevron(j == 0, j == cols - 1),
                                  child: Material(
                                    color: name == 'Incubated'
                                        ? const Color(0xff931019)
                                        : const Color(0xff28292b),
                                    child: InkWell(
                                      onTap: () => open(groupFilter(name)),
                                      child: Padding(
                                        padding: EdgeInsets.fromLTRB(
                                          j == 0 ? 12 : 20,
                                          8,
                                          14,
                                          8,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            SizedBox(
                                              height: 36,
                                              child: Align(
                                                alignment: Alignment.centerLeft,
                                                child: Text(
                                                  name,
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    height: 1.2,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  strutStyle: const StrutStyle(
                                                    fontSize: 13,
                                                    height: 1.2,
                                                  ),
                                                  textHeightBehavior:
                                                      const TextHeightBehavior(),
                                                ),
                                              ),
                                            ),
                                            Text(
                                              '${p.counts[name]}',
                                              style: const TextStyle(
                                                fontSize: 23,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 5),
            const Row(
              children: [
                Icon(Icons.info_outline, size: 17, color: muted),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Overdue, due soon and blocked are filters on open tasks. A task can appear in more than one view.',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

class _Chevron extends CustomClipper<Path> {
  final bool first, last;
  _Chevron(this.first, this.last);
  @override
  Path getClip(Size size) {
    final w = size.width, h = size.height;
    return Path()
      ..moveTo(0, 0)
      ..lineTo(last ? w : w - 13, 0)
      ..lineTo(w, h / 2)
      ..lineTo(last ? w : w - 13, h)
      ..lineTo(0, h)
      ..lineTo(first ? 0 : 13, h / 2)
      ..close();
  }

  @override
  bool shouldReclip(_Chevron old) => old.first != first || old.last != last;
}

class _QueuePanel extends StatefulWidget {
  final Portfolio portfolio;
  final ValueChanged<String> list;
  final ValueChanged<Json> open;
  final VoidCallback? add;
  final ValueChanged<Json> profile;
  const _QueuePanel(
    this.portfolio,
    this.list,
    this.open,
    this.profile,
    this.add,
  );
  @override
  State<_QueuePanel> createState() => _QueueState();
}

class _QueueState extends State<_QueuePanel> {
  String view = 'Overdue';
  @override
  Widget build(BuildContext context) {
    final p = widget.portfolio, rows = p.work(view);
    return _panel(
      LayoutBuilder(
        builder: (context, box) {
          final table = box.maxWidth >= 540;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('Task Queue', style: _title)),
                  IconButton(
                    tooltip: 'View matching tasks',
                    onPressed: () => widget.list(view),
                    icon: const Icon(Icons.arrow_outward, size: 19),
                  ),
                ],
              ),
              Row(
                children: [
                  for (final key in ['Overdue', 'Due soon', 'My tasks'])
                    Flexible(
                      child: InkWell(
                        onTap: () => setState(() => view = key),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: table ? 10 : 3,
                          ),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                width: 3,
                                color: view == key
                                    ? accent
                                    : Colors.transparent,
                              ),
                            ),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              key == 'My tasks'
                                  ? 'My Tasks'
                                  : '${key == 'Due soon' ? 'Due Soon' : key} (${p.work(key).length})',
                              style: TextStyle(
                                fontSize: table ? 15 : 14,
                                fontWeight: FontWeight.w600,
                                color: view == key ? accent : ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const Divider(height: 1),
              if (rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 44),
                  child: Column(
                    children: [
                      Icon(
                        p.tasks.isEmpty
                            ? Icons.playlist_add_outlined
                            : Icons.task_alt,
                        size: 34,
                        color: muted,
                      ),
                      const SizedBox(height: 12),
                      if (p.tasks.isEmpty)
                        Text(
                          p.startups.isEmpty
                              ? 'Register a startup to begin tracking tasks.'
                              : 'No tasks yet.',
                          textAlign: TextAlign.center,
                        )
                      else
                        Text(switch (view) {
                          'Overdue' => 'No overdue tasks',
                          'Due soon' => 'No deadlines in the next seven days',
                          _ => 'No open tasks assigned to you',
                        }, textAlign: TextAlign.center),
                      const SizedBox(height: 8),
                      if (p.tasks.isEmpty && widget.add != null)
                        TextButton(
                          onPressed: widget.add,
                          child: const Text('Create first task'),
                        )
                      else
                        TextButton(
                          onPressed: () => widget.list('All tasks'),
                          child: const Text('View all tasks'),
                        ),
                    ],
                  ),
                )
              else ...[
                if (table) _taskRow(null),
                for (final t in rows.take(5)) ...[
                  if (table)
                    _taskRow(t)
                  else
                    _taskTile(t, () => widget.open(t)),
                  const Divider(height: 1),
                ],
                if (rows.length > 5)
                  TextButton(
                    onPressed: () => widget.list(view),
                    child: Text('View all ${rows.length} tasks'),
                  ),
              ],
            ],
          );
        },
      ),
      inset: 14,
    );
  }

  Widget _taskRow(Json? t) {
    final head = t == null;
    final status = t?['status'];
    final color = switch (status) {
      'Waiting' => const Color(0xff533b1d),
      'Blocked' => const Color(0xff67191b),
      'In Progress' => const Color(0xff263c55),
      _ => line,
    };
    Widget cell(String s, int flex, {Color? color}) => Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Text(
          s,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: head ? FontWeight.w600 : FontWeight.w500,
            color: color,
          ),
        ),
      ),
    );
    return InkWell(
      onTap: head ? null : () => widget.open(t),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 49),
        child: Row(
          children: [
            Icon(
              head ? Icons.checklist : Icons.assignment_outlined,
              size: 17,
              color: muted,
            ),
            const SizedBox(width: 8),
            cell(t?['description'] ?? 'Task', 34),
            if (head)
              cell('Startup', 17)
            else
              Expanded(
                flex: 17,
                child: InkWell(
                  onTap: () => widget.profile(
                    widget.portfolio.startups.firstWhere(
                      (s) => s['id'] == t['startup_id'],
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      t['startup_name'],
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        decoration: TextDecoration.underline,
                        decorationColor: muted,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
            cell(
              head
                  ? 'Due Date'
                  : t['deadline'] == null
                  ? 'Unscheduled'
                  : _dateLabel(t['deadline']),
              19,
              color: t?['flags']['overdue'] == true ? accent : ink,
            ),
            SizedBox(
              width: 50,
              child: head
                  ? const Text('Owner', style: TextStyle(fontSize: 12))
                  : Center(
                      child: Tooltip(
                        message: t['assignee_name'],
                        child: CircleAvatar(
                          radius: 15,
                          backgroundColor: line,
                          child: Text(
                            _initials(t['assignee_name']),
                            style: const TextStyle(color: ink, fontSize: 12),
                          ),
                        ),
                      ),
                    ),
            ),
            SizedBox(
              width: 88,
              child: head
                  ? const Center(
                      child: Text('Status', style: TextStyle(fontSize: 12)),
                    )
                  : Container(
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(30),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Text(
                        status,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
            ),
            SizedBox(
              width: 24,
              child: head ? null : const Icon(Icons.more_horiz, size: 19),
            ),
          ],
        ),
      ),
    );
  }
}

const _months = [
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

class _PortfolioPanel extends StatefulWidget {
  final Portfolio portfolio;
  final ValueChanged<String> open;
  final ValueChanged<Json> profile;
  const _PortfolioPanel(this.portfolio, this.open, this.profile);
  @override
  State<_PortfolioPanel> createState() => _PortfolioState();
}

class _PortfolioState extends State<_PortfolioPanel> {
  int period = 6;
  Future<void> month(DateTime date, List<Json> records) async {
    final selected = await showDialog<Json>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          '${_months[date.month - 1]} ${date.year} · ${records.length} added',
        ),
        scrollable: true,
        content: SizedBox(
          width: 430,
          child: Column(
            children: [
              if (records.isEmpty)
                const Text('No startups registered this month.'),
              for (final r in records)
                ListTile(
                  title: Text(r['name']),
                  subtitle: Text(r['id']),
                  onTap: () => Navigator.pop(ctx, r),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
    if (selected != null && mounted) widget.profile(selected);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.portfolio, total = p.startups.length;
    final series = p.registrations(period);
    final entries = series.entries.toList();
    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Portfolio Overview', style: _title),
          const SizedBox(height: 8),
          for (final entry in {...p.counts, ...p.other}.entries)
            InkWell(
              onTap: () => widget.open(
                pipelineGroups.containsKey(entry.key)
                    ? groupFilter(entry.key)
                    : entry.key,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Text(
                        entry.key,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 7,
                      child: LinearProgressIndicator(
                        value: total == 0 ? 0 : entry.value / total,
                        backgroundColor: const Color(0xff36373a),
                        color: const Color(0xffff3337),
                        minHeight: 11,
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 74,
                      child: Text(
                        '${entry.value} (${total == 0 ? 0 : (100 * entry.value / total).round()}%)',
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const Divider(height: 22),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'New startups added',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
              ),
              DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: period,
                  isDense: true,
                  style: const TextStyle(fontSize: 13, color: ink),
                  items: [
                    for (final n in [3, 6, 12])
                      DropdownMenuItem(value: n, child: Text('Last $n months')),
                  ],
                  onChanged: (v) => setState(() => period = v!),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 132,
            child: LayoutBuilder(
              builder: (context, box) {
                final numbers = entries.map((e) => e.value.length).toList();
                final top = math.max(
                  3,
                  (numbers.reduce(math.max) / 3).ceil() * 3,
                );
                final narrow = box.maxWidth / period < 32;
                return Row(
                  children: [
                    SizedBox(
                      width: 30,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (int i = 3; i >= 0; i--)
                              Text(
                                '${i * top ~/ 3}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: muted,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: Stack(
                        children: [
                          Positioned.fill(
                            bottom: 24,
                            child: CustomPaint(painter: _Trend(numbers, top)),
                          ),
                          Row(
                            children: [
                              for (final (idx, e) in entries.indexed)
                                Expanded(
                                  child: Tooltip(
                                    message:
                                        '${_months[e.key.month - 1]} ${e.key.year} · ${e.value.length} startups',
                                    child: InkWell(
                                      onTap: () => month(e.key, e.value),
                                      child: Align(
                                        alignment: Alignment.bottomCenter,
                                        child: Text(
                                          narrow && idx.isOdd
                                              ? ''
                                              : _months[e.key.month - 1],
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: muted,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
      inset: 16,
    );
  }
}

class _Trend extends CustomPainter {
  final List<int> values;
  final int top;
  _Trend(this.values, this.top);
  @override
  void paint(Canvas canvas, Size size) {
    final base = size.height - 7;
    final h = size.height - 14;
    final pen = Paint()
      ..strokeWidth = 1
      ..color = line;
    for (int j = 0; j < 4; j++) {
      final y = base - h * j / 3;
      for (double x = 0; x < size.width; x += 8) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(size.width, x + 5), y),
          pen,
        );
      }
    }
    final points = [
      for (final (i, count) in values.indexed)
        Offset(size.width * (i + .5) / values.length, base - h * count / top),
    ];
    final area = Path()
      ..addPolygon([
        ...points,
        Offset(points.last.dx, base),
        Offset(points.first.dx, base),
      ], true);
    canvas.drawPath(
      area,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x99fa3235), Color(0x11fa3235)],
        ).createShader(Offset.zero & size),
    );
    pen
      ..color = const Color(0xffff3035)
      ..strokeWidth = 2.5;
    canvas.drawPath(
      Path()..addPolygon(points, false),
      pen..style = PaintingStyle.stroke,
    );
    for (final point in points) {
      canvas.drawCircle(point, 4, Paint()..color = ink);
      canvas.drawCircle(point, 4, pen);
    }
  }

  @override
  bool shouldRepaint(_Trend old) => old.values != values;
}
