part of 'main.dart';

class _Mark extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 82, s.height / 44);
    void polygon(Color color, List<double> points) {
      final path = Path()..moveTo(points[0], points[1]);
      for (int i = 2; i < points.length; i += 2) {
        path.lineTo(points[i], points[i + 1]);
      }
      c.drawPath(path..close(), Paint()..color = color);
    }

    const red = Color(0xfff31c25);
    polygon(ink, [1, 4, 27, 4, 22, 12, 6, 12]);
    polygon(ink, [
      6,
      17,
      21,
      17,
      18,
      24,
      13,
      24,
      13,
      32,
      21,
      32,
      25,
      40,
      6,
      40,
    ]);
    polygon(ink, [
      55,
      4,
      81,
      4,
      76,
      12,
      64,
      12,
      64,
      32,
      70,
      32,
      66,
      40,
      55,
      40,
    ]);
    polygon(red, [29, 3, 35, 12, 23, 12]);
    polygon(red, [25, 15, 33, 15, 35, 35, 29, 41, 23, 35]);
    polygon(red, [36, 3, 59, 22, 36, 41, 36, 29, 44, 22, 36, 15]);
    for (int i = 0; i < 3; i++) {
      c.drawRect(
        Rect.fromLTWH(70 + i * 4, 36 - i * 5, 2, 5 + i * 5),
        Paint()..color = red,
      );
    }
    polygon(red, [76, 28, 79, 22, 82, 28]);
  }

  @override
  bool shouldRepaint(_Mark oldDelegate) => false;
}

String _initials(String name) => name
    .trim()
    .split(RegExp(r'\s+'))
    .where((s) => s.isNotEmpty)
    .take(2)
    .map((s) => s.characters.first.toUpperCase())
    .join();

class _Sidebar extends StatelessWidget {
  final int selected;
  final ValueChanged<int> navigate;
  const _Sidebar(this.selected, this.navigate);
  @override
  Widget build(BuildContext context) => Container(
    width: (MediaQuery.sizeOf(context).width * .156).clamp(200, 270),
    decoration: const BoxDecoration(
      color: Color(0xff090a0c),
      border: Border(right: BorderSide(color: Color(0xff232427))),
    ),
    child: ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 28, horizontal: 8),
          child: FittedBox(fit: BoxFit.scaleDown, child: Brand()),
        ),
        const Divider(height: 1),
        const SizedBox(height: 40),
        for (final (index, item) in _WorkspaceState.pages.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: selected == index
                  ? const Color(0xffc71920)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                selected: selected == index,
                selectedColor: ink,
                iconColor: ink,
                textColor: ink,
                minTileHeight: 48,
                horizontalTitleGap: 16,
                leading: Icon(item.$2, size: 23),
                title: Text(
                  item.$1,
                  style: TextStyle(
                    fontWeight: selected == index
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
                onTap: () => navigate(index),
              ),
            ),
          ),
      ],
    ),
  );
}

class _TopBar extends StatelessWidget {
  final bool desktop, overdue;
  final Json user;
  final VoidCallback search, refresh, alerts, logout;
  const _TopBar({
    required this.desktop,
    required this.overdue,
    required this.user,
    required this.search,
    required this.refresh,
    required this.alerts,
    required this.logout,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: desktop ? 24 : 6, vertical: 10),
    child: Row(
      children: [
        if (!desktop) ...[
          IconButton(
            onPressed: () => Scaffold.of(context).openDrawer(),
            icon: const Icon(Icons.menu),
            tooltip: 'Menu',
          ),
          const Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    _SmallLogo(),
                    SizedBox(width: 6),
                    Text(
                      'EIDC',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: search,
            tooltip: 'Search workspace',
            icon: const Icon(Icons.search),
          ),
        ],
        if (desktop) ...[
          Expanded(
            flex: 55,
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 670),
                child: Material(
                  color: const Color(0xff1e1f21),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: const BorderSide(color: Color(0xff565759)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: search,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.search, size: 23),
                          const SizedBox(width: 11),
                          const Expanded(
                            child: Text(
                              'Search startups, tasks, or founders...',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 15, color: muted),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: line,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: const Text('⌘  K'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const Spacer(flex: 35),
        ],
        IconButton(
          onPressed: refresh,
          tooltip: 'Refresh workspace',
          icon: const Icon(Icons.refresh, size: 21, color: muted),
        ),
        IconButton(
          onPressed: alerts,
          tooltip: 'Overdue tasks',
          icon: Badge(
            isLabelVisible: overdue,
            backgroundColor: accent,
            child: const Icon(Icons.notifications_none_outlined, size: 26),
          ),
        ),
        if (desktop) const SizedBox(width: 16),
        PopupMenuButton<String>(
          tooltip: 'Account',
          onSelected: (_) => logout(),
          itemBuilder: (_) => [
            PopupMenuItem(
              enabled: false,
              child: Text("${user['name']} · ${user['role']}"),
            ),
            const PopupMenuItem(value: 'logout', child: Text('Sign out')),
          ],
          child: Row(
            children: [
              CircleAvatar(
                radius: desktop ? 21 : 16,
                backgroundColor: line,
                child: Text(
                  _initials(user['name']),
                  style: TextStyle(
                    color: ink,
                    fontWeight: FontWeight.w600,
                    fontSize: desktop ? 15 : 12,
                  ),
                ),
              ),
              if (desktop) const Icon(Icons.expand_more),
            ],
          ),
        ),
        const SizedBox(width: 6),
      ],
    ),
  );
}

class _SmallLogo extends StatelessWidget {
  const _SmallLogo();
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(38, 22), painter: _Mark());
}

Future<void> _findRecord(_WorkspaceState workspace) async {
  final data = workspace.data;
  String term = '';
  final choice = await showDialog<(bool, Json)>(
    context: workspace.context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) {
        final matches = <(bool, Json)>[
          for (final s in data['startups'])
            if ([
              s['name'],
              s['id'],
              s['founder'],
            ].join(' ').toLowerCase().contains(term))
              (true, s as Json),
          for (final t in data['tasks'])
            if ([
              t['description'],
              t['id'],
              t['startup_name'],
            ].join(' ').toLowerCase().contains(term))
              (false, t as Json),
        ];
        return Dialog(
          insetPadding: const EdgeInsets.all(16),
          child: SizedBox(
            width: 600,
            height: 480,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  TextField(
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: 'Startup, founder, task or ID',
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ),
                    onChanged: (s) =>
                        update(() => term = s.trim().toLowerCase()),
                  ),
                  if (matches.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('No matching records'),
                    ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: matches.length,
                      itemBuilder: (_, i) {
                        final (startup, row) = matches[i];
                        return ListTile(
                          leading: Icon(
                            startup
                                ? Icons.rocket_launch_outlined
                                : Icons.check_box_outlined,
                          ),
                          title: Text(row[startup ? 'name' : 'description']),
                          subtitle: Text(row['id']),
                          onTap: () => Navigator.pop(ctx, matches[i]),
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
  if (choice == null || !workspace.mounted) return;
  if (choice.$1) {
    workspace.details(choice.$2);
  } else {
    workspace.openTask(task: choice.$2);
  }
}
