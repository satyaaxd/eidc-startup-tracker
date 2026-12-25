typedef RecordMap = Map<String, dynamic>;

/// Display groups only. Neither task state nor dashboard navigation writes status.
const pipelineGroups = {
  'Discovered': ['Discovered'],
  'Verification Pending': ['Verification Pending'],
  'Founder Outreach': ['Not Approached', 'Contacted', 'Founder Interested'],
  'Initial Assessment': ['Initial Assessment'],
  'Support in Progress': [
    'Support in Progress',
    'Incubation Application in Progress',
    'Under Incubation Review',
  ],
  'Incubated': ['Incubated'],
};

const groupPrefix = 'Group · ';
String groupFilter(String name) =>
    pipelineGroups[name]!.length == 1 ? name : '$groupPrefix$name';

bool inStatus(RecordMap startup, String filter) {
  if (filter == 'All statuses') return true;
  if (filter.startsWith(groupPrefix)) {
    return pipelineGroups[filter.substring(groupPrefix.length)]!.contains(
      startup['status'],
    );
  }
  return startup['status'] == filter;
}

bool openWork(RecordMap task) =>
    !['Completed', 'Cancelled'].contains(task['status']);
bool inTaskView(RecordMap t, String view, int userId) => switch (view) {
  'Open' => openWork(t),
  'My tasks' => openWork(t) && t['assignee'] == userId,
  'Overdue' => openWork(t) && t['flags']['overdue'] == true,
  'Due soon' => openWork(t) && t['flags']['due_soon'] == true,
  'Follow-up due' => openWork(t) && t['flags']['waiting_follow_up_due'] == true,
  'Stale' => openWork(t) && t['flags']['stale'] == true,
  'All tasks' => true,
  _ => t['status'] == view,
};

class Portfolio {
  final List<RecordMap> startups, tasks;
  final int userId;
  final DateTime today;
  Portfolio(RecordMap data)
    : startups = (data['startups'] as List).cast<RecordMap>(),
      tasks = (data['tasks'] as List).cast<RecordMap>(),
      userId = data['user']['id'],
      today = DateTime.parse(data['today']);

  List<RecordMap> work(String view) =>
      tasks.where((t) => inTaskView(t, view, userId)).toList();
  List<RecordMap> get needsAction {
    final assigned = tasks.where(openWork).map((t) => t['startup_id']).toSet();
    return startups
        .where(
          (s) =>
              !assigned.contains(s['id']) &&
              !const {
                'Incubated',
                'On Hold',
                'Closed',
                'Referred',
              }.contains(s['status']),
        )
        .toList();
  }

  late final counts = {
    for (final group in pipelineGroups.keys)
      group: startups.where((s) => inStatus(s, groupFilter(group))).length,
  };
  late final Map<String, int> other = _remainingCounts();
  Map<String, int> _remainingCounts() {
    final known = pipelineGroups.values.expand((s) => s).toSet();
    final others = <String, int>{};
    for (final s in startups) {
      final String status = s['status'];
      if (!known.contains(status)) {
        others.update(status, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    return others;
  }

  // PostgreSQL timestamps are absolute instants. Older previews used Asia/Kolkata.
  Map<DateTime, List<RecordMap>> registrations(int months) {
    final buckets = {
      for (int n = months - 1; n >= 0; n--)
        DateTime.utc(today.year, today.month - n): <RecordMap>[],
    };
    for (final row in startups) {
      final date = row['registered_on'] != null
          ? DateTime.parse(row['registered_on'])
          : DateTime.parse(
              row['created_at'],
            ).toUtc().add(const Duration(hours: 5, minutes: 30));
      buckets[DateTime.utc(date.year, date.month)]?.add(row);
    }
    return buckets;
  }
}
