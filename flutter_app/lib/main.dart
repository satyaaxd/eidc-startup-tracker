import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import 'package:flutter/services.dart';
import 'dart:math' as math;
import 'dart:convert';
import 'portfolio.dart';
import 'google_stub.dart' if (dart.library.js_interop) 'google_web.dart';
import 'download_stub.dart' if (dart.library.js_interop) 'download_web.dart';
part 'profile_download.dart';
part 'pitch_deck.dart';
part 'startup_page.dart';
part 'tasks.dart';
part 'workflow.dart';
part 'auth.dart';
part 'reports.dart';
part 'shell.dart';
part 'dashboard.dart';

typedef Json = Map<String, dynamic>;
const accent = Color(0xffff5358);
const ink = Color(0xfffafafa);
const muted = Color(0xffc3c4c8);
const canvas = Color(0xff0e0f11);
const surface = Color(0xff18191b);
const line = Color(0xff414245);
const primaryRed = Color(0xffda161e);
final api = Dio(
  BaseOptions(
    headers: {'X-EIDC-Client': 'web'},
    baseUrl:
        (Uri.base.hasAuthority && Uri.base.host.isNotEmpty
                ? Uri.base
                : Uri.parse('http://127.0.0.1:18010'))
            .resolve(
              const String.fromEnvironment('API_URL', defaultValue: '/api'),
            )
            .toString(),
    connectTimeout: const Duration(seconds: 10),
  ),
);
void main() => runApp(const TrackerApp());

class TrackerApp extends StatelessWidget {
  const TrackerApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'EIDC Startup Tracker',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        brightness: Brightness.dark,
        seedColor: primaryRed,
        onSurface: ink,
        onSurfaceVariant: muted,
        primaryContainer: const Color(0xff81151d),
        onPrimaryContainer: ink,
        secondaryContainer: const Color(0xffa2161e),
        onSecondaryContainer: ink,
        primary: accent,
        surface: surface,
      ),
      dividerColor: line,
      dialogTheme: const DialogThemeData(backgroundColor: surface),
      appBarTheme: const AppBarTheme(backgroundColor: canvas),
      scaffoldBackgroundColor: canvas,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryRed,
          foregroundColor: ink,
          minimumSize: const Size(48, 46),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    ),
    home: const Entry(),
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) => const Row(
    children: [
      SizedBox(width: 56, height: 32, child: _SmallLogo()),
      SizedBox(width: 12),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'EIDC',
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.bold,
              color: ink,
            ),
          ),
          Text('Startup Tracker', style: TextStyle(color: muted, fontSize: 13)),
        ],
      ),
    ],
  );
}

class Workspace extends StatefulWidget {
  final Json initial;
  final VoidCallback logout;
  const Workspace({super.key, required this.initial, required this.logout});
  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  late Json data = widget.initial;
  Json get user => data['user'];
  bool get canCreate =>
      ['Administrator', 'Record Owner'].contains(user['role']);
  String query = '', status = 'All statuses';
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<Json?> refresh([String? id]) async {
    try {
      final Json result = (await api.get('/workspace')).data;
      if (!mounted) return null;
      setState(() => data = result);
      if (id != null) {
        return (data['startups'] as List).firstWhere((r) => r['id'] == id);
      }
    } on DioException catch (e) {
      if (mounted) {
        if (e.response?.statusCode == 401) {
          return null;
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Unable to reload profiles. Try refreshing.'),
            ),
          );
        }
      }
    }
    return null;
  }

  Future<void> edit() async {
    final id = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => Editor(data: data),
    );
    if (id == null || !mounted) return;
    search.clear();
    query = '';
    status = 'All statuses';
    final updated = await refresh(id);
    if (mounted && updated != null) await details(updated);
  }

  Future<void> openTask({Json? task}) async {
    final saved = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => TaskEditor(data: data, task: task),
    );
    if (saved == null || !mounted) return;
    await refresh();
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$saved saved')));
    }
  }

  Future<void> details(Json row) async {
    final String id = row['id'];
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        settings: RouteSettings(name: '/startups/$id'),
        builder: (_) => StartupPage(
          id: id,
          initial: data,
          reload: () async => await refresh(id) == null ? null : data,
        ),
      ),
    );
  }

  int page = 0;
  String taskView = 'All tasks';
  void navigate(
    int index, {
    String task = 'All tasks',
    String stage = 'All statuses',
  }) {
    setState(() {
      page = index;
      taskView = task;
      status = stage;
      query = '';
      search.clear();
    });
  }

  void addWork() => openTask();

  static const pages = [
    ('Dashboard', Icons.dashboard_outlined),
    ('Startups', Icons.rocket_launch_outlined),
    ('Tasks', Icons.checklist),
    ('Reports', Icons.insights),
    ('Team', Icons.people_outline),
    ('Settings', Icons.settings_outlined),
  ];
  Widget summary(List all) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Text(pages[page].$1, style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 18),
      if (page == 3)
        _Reports(
          data: data,
          profile: details,
          task: (t) => openTask(task: t),
          stage: (s) => navigate(1, stage: s),
          queue: (q) => navigate(2, task: q),
        )
      else if (page == 4)
        teamPage()
      else
        settingsPage(),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 960;
    final List all = data['startups'];
    final rows = all
        .where(
          (r) =>
              inStatus(r, status) &&
              [
                r['name'],
                r['founder'],
                r['id'],
              ].join(' ').toLowerCase().contains(query.toLowerCase()),
        )
        .toList();
    final desktop = wide;
    final content = page == 0
        ? _Dashboard(
            data: data,
            addStartup: canCreate ? () => edit() : null,
            addTask:
                data['can_add_tasks'] == true && (canCreate || all.isNotEmpty)
                ? addWork
                : null,
            startupList: (stage) => navigate(1, stage: stage),
            taskList: (view) => navigate(2, task: view),
            profile: details,
            openTask: (t) => openTask(task: t),
          )
        : page == 2
        ? TaskBoard(
            initialView: taskView,
            key: ValueKey(taskView),
            data: data,
            refresh: () => refresh(),
            register: () => edit(),
            open: (task) => openTask(task: task),
          )
        : page != 1
        ? summary(all)
        : Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1160),
              child: ListView(
                padding: EdgeInsets.all(wide ? 36 : 16),
                children: [
                  Text(
                    '${data['demo'] == true ? 'LOCAL PREVIEW' : 'EIDC'}   /   ${user['role'].toUpperCase()}',
                    style: const TextStyle(
                      letterSpacing: 1.1,
                      color: accent,
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    runSpacing: 14,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Startups (${rows.length})',
                        style: const TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.bold,
                          color: ink,
                        ),
                      ),
                      if (canCreate)
                        FilledButton.icon(
                          onPressed: () => edit(),
                          icon: const Icon(Icons.add),
                          label: const Text('Add startup'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: wide ? 340 : double.infinity,
                        child: TextField(
                          controller: search,
                          onChanged: (v) => setState(() => query = v.trim()),
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            hintText: 'Search startup, founder or ID',
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 238,
                        child: DropdownButtonFormField<String>(
                          key: ValueKey(status),
                          initialValue: status,
                          isExpanded: true,
                          items: choices([
                            'All statuses',
                            for (final group in pipelineGroups.keys)
                              if (pipelineGroups[group]!.length > 1)
                                groupFilter(group),
                            ...data['statuses'],
                          ]),
                          onChanged: (v) => setState(() => status = v!),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Refresh profiles',
                        onPressed: () => refresh(),
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Material(
                    color: surface,
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        if (rows.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 66,
                              horizontal: 20,
                            ),
                            child: Column(
                              children: [
                                const CircleAvatar(
                                  radius: 30,
                                  child: Icon(
                                    Icons.rocket_launch_outlined,
                                    size: 28,
                                  ),
                                ),
                                const SizedBox(height: 18),
                                Text(
                                  all.isEmpty
                                      ? 'No startups yet'
                                      : 'No matching startups',
                                  style: const TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.bold,
                                    color: ink,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  all.isEmpty
                                      ? (canCreate
                                            ? 'Select Add startup to register your first venture.'
                                            : 'Profiles will appear here once registered.')
                                      : 'Try another name or clear your filters.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: muted),
                                ),
                              ],
                            ),
                          ),
                        for (final r in rows) ...[
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 10,
                            ),
                            onTap: () => details(r),
                            leading: wide
                                ? CircleAvatar(
                                    child: Text(
                                      r['name'].toString().characters.first,
                                    ),
                                  )
                                : null,
                            title: Text(
                              r['name'],
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              [
                                if (r['is_sample'] == true) 'Sample',
                                r['id'],
                                if (r['founder'] != '') r['founder'],
                                r['stage'],
                                r['owner_name'],
                                "${(data['tasks'] as List).where((t) => t['startup_id'] == r['id']).length} tasks",
                                if (!wide) r['status'],
                              ].join('  ·  '),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (wide)
                                  Chip(
                                    label: Text(r['status']),
                                    side: BorderSide.none,
                                    backgroundColor: const Color(0xff393a3d),
                                  ),
                                const Icon(Icons.chevron_right),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
            _findRecord(this),
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            _findRecord(this),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          drawer: desktop
              ? null
              : Builder(
                  builder: (ctx) => Drawer(
                    child: _Sidebar(page, (index) {
                      Navigator.pop(ctx);
                      navigate(index);
                    }),
                  ),
                ),
          body: SafeArea(
            child: Row(
              children: [
                if (desktop) _Sidebar(page, navigate),
                Expanded(
                  child: Column(
                    children: [
                      _TopBar(
                        desktop: desktop,
                        user: user,
                        overdue: (data['tasks'] as List).any(
                          (t) => t['flags']['overdue'] == true,
                        ),
                        search: () => _findRecord(this),
                        refresh: () => refresh(),
                        alerts: () => navigate(2, task: 'Overdue'),
                        logout: widget.logout,
                      ),
                      Expanded(child: content),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const fields = {
  'name': 'Startup name',
  'founder': 'Founder name',
  'contact': 'Founder contact (restricted)',
  'department': 'Department / year',
  'problem': 'Problem statement',
  'solution': 'Solution',
  'support': 'Support required',
};
List<DropdownMenuItem<String>> choices(List items) => [
  for (final v in items)
    DropdownMenuItem<String>(
      value: v,
      child: Text(v, overflow: TextOverflow.ellipsis),
    ),
];

class Editor extends StatefulWidget {
  final Json data;
  final Json? row;
  const Editor({super.key, required this.data, this.row});
  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  final form = GlobalKey<FormState>();
  late final admin = widget.data['user']['role'] == 'Administrator';
  late final Json values = {
    'owner': widget.data['user']['id'],
    'stage': 'Unknown',
    'verification': 'Unverified',
    'status': 'Discovered',
    if (widget.row != null)
      for (final k in [
        ...fields.keys,
        'stage',
        'verification',
        'status',
        'owner',
        'version',
      ])
        k: widget.row![k],
  };
  bool saving = false;
  String? error;
  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final r = widget.row;
      final result = r == null
          ? await api.post('/startups', data: values)
          : await api.put("/startups/${r['id']}", data: values);
      if (mounted) Navigator.pop(context, result.data['id']);
    } on DioException catch (e) {
      if (!mounted) return;
      final payload = e.response?.data;
      final detail = payload is Map ? payload['detail'] : null;
      if (detail is Map && detail['matches'] != null) {
        final List matches = detail['matches'];
        final proceed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            scrollable: true,
            title: const Text('Possible duplicate'),
            content: Text(
              matches.map((m) => "${m['name']} · ${m['id']}").join('\n'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Go back'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Different startup'),
              ),
            ],
          ),
        );
        if (mounted && proceed == true) {
          values['reviewed'] = [
            ...?values['reviewed'],
            ...matches.map((m) => m['id']),
          ];
          await save();
        }
      } else {
        error = detail is String
            ? detail
            : 'Could not save. Check the fields and your session.';
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return AlertDialog(
      constraints: const BoxConstraints(maxWidth: 548),
      insetPadding: compact ? const EdgeInsets.all(8) : null,
      titlePadding: compact ? const EdgeInsets.fromLTRB(16, 16, 16, 0) : null,
      contentPadding: compact ? const EdgeInsets.fromLTRB(16, 6, 16, 16) : null,
      actionsPadding: compact ? const EdgeInsets.fromLTRB(12, 8, 12, 12) : null,
      actionsOverflowButtonSpacing: 6,
      clipBehavior: Clip.antiAlias,
      scrollable: true,
      title: Text(widget.row == null ? 'Add startup' : 'Edit profile'),
      content: SizedBox(
        width: double.maxFinite,
        child: IgnorePointer(
          ignoring: saving,
          child: Form(
            key: form,
            child: Column(
              children: [
                for (final f in fields.entries)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: TextFormField(
                      initialValue: values[f.key],
                      maxLength: f.key == 'name' ? 150 : 4000,
                      maxLines:
                          ['problem', 'solution', 'support'].contains(f.key)
                          ? 2
                          : 1,
                      decoration: InputDecoration(
                        labelText: f.value,
                        counterText: '',
                      ),
                      onChanged: (v) {
                        values[f.key] = v;
                        if (f.key == 'name') values.remove('reviewed');
                      },
                      validator: (v) =>
                          f.key == 'name' && (v ?? '').trim().isEmpty
                          ? 'Enter a working name'
                          : null,
                    ),
                  ),
                const SizedBox(height: 14),
                DropdownButtonFormField<int>(
                  initialValue: values['owner'],
                  isExpanded: true,
                  isDense: false,
                  itemHeight: null,
                  decoration: const InputDecoration(labelText: 'Record owner'),
                  items: [
                    for (final o in widget.data['owners'])
                      DropdownMenuItem<int>(
                        value: o['id'],
                        child: Text(o['name'], softWrap: true),
                      ),
                  ],
                  onChanged: admin ? (v) => values['owner'] = v : null,
                ),
                for (final key in ['stage', 'verification', 'status'])
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: DropdownButtonFormField<String>(
                      initialValue: values[key],
                      isExpanded: true,
                      isDense: false,
                      itemHeight: null,
                      decoration: InputDecoration(
                        labelText: {
                          'stage': 'Startup stage',
                          'verification': 'Verification',
                          'status': 'Incubation status',
                        }[key],
                      ),
                      items: [
                        for (final value
                            in widget.data[{
                              'stage': 'stages',
                              'verification': 'verification',
                              'status': 'statuses',
                            }[key]])
                          DropdownMenuItem<String>(
                            value: value,
                            child: Text(value, softWrap: true),
                          ),
                      ],
                      onChanged: key == 'status' && !admin
                          ? null
                          : (v) => values[key] = v,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (error != null)
          Text(error!, style: const TextStyle(color: Colors.red)),
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: saving ? null : save,
          child: Text(saving ? 'Saving…' : 'Save startup'),
        ),
      ],
    );
  }
}
