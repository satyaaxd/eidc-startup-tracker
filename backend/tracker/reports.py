"""Reporting-period events and clearly separated current snapshots."""
import csv
import io
from datetime import date, datetime
from zoneinfo import ZoneInfo

from fastapi import HTTPException
from sqlalchemy import text

from tracker.workflow import rules


def monthly_report(db, month):
    try:
        start = date.fromisoformat(month + "-01")
        end = date(start.year + (start.month == 12), start.month % 12 + 1, 1)
        if start.strftime("%Y-%m") != month or start.year < 1900:
            raise ValueError()
    except ValueError:
        raise HTTPException(422, "Use a calendar month in YYYY-MM format.")
    zone = ZoneInfo(rules(db).timezone)
    params = dict(start=datetime.combine(start, datetime.min.time(), zone),
                  end=datetime.combine(end, datetime.min.time(), zone))
    today = datetime.now(zone).date()
    groups = {}

    def add(group, label, key=None):
        ids = groups.setdefault(group, {}).setdefault(label, set())
        if key:
            ids.add(key)

    transitions = {"Contacted": "Founders contacted", "Founder Interested": "Founder interested",
                   "Initial Assessment": "Initial assessment", "Incubated": "Incubated",
                   "Referred": "Referred", "On Hold": "On hold", "Closed": "Closed"}
    for label in ["Registered", "Verified", *transitions.values()]:
        add("Startup activity", label)
    for s in db.execute(text("SELECT id, created_at, status FROM startups")):
        if start <= s.created_at.astimezone(zone).date() < end:
            add("Startup activity", "Registered", s.id)
        add("Current pipeline", s.status, s.id)
    for e in db.execute(text("""
        WITH changes AS (
          SELECT startup_id, happened_at, status, verification,
                 lag(status) OVER w AS previous, lag(verification) OVER w AS prior_verification
          FROM startup_events WINDOW w AS (PARTITION BY startup_id ORDER BY happened_at, id)
        ) SELECT * FROM changes WHERE happened_at>=:start AND happened_at<:end
    """), params):
        if e.status != e.previous and e.status in transitions:
            add("Startup activity", transitions[e.status], e.startup_id)
        if e.verification == "Verified" and e.prior_verification != "Verified":
            add("Startup activity", "Verified", e.startup_id)

    for label in ["Created", "Completed", "Cancelled", "Mentor connect created", "Mentor connect completed"]:
        add("Task activity", label)
    add("Current workload", "Overdue")
    for t in db.execute(text("""SELECT t.id, t.created_at, t.completed_date, t.deadline,
              t.status, t.category, m.name, m.id AS member
              FROM tasks t JOIN members m ON m.id=t.assignee""")):
        if t.status not in ("Completed", "Cancelled") and t.deadline and t.deadline < today:
            add("Current workload", "Overdue", t.id)
        for action, day in (("Created", t.created_at.astimezone(zone).date()), ("Completed", t.completed_date)):
            if day and start <= day < end:
                add("Task activity", action, t.id)
                add(action + " by owner", f"{t.name} (#{t.member})", t.id)
                add(action + " by category", t.category, t.id)
                if t.category == "Mentor Connect":
                    add("Task activity", "Mentor connect " + action.lower(), t.id)
    for e in db.execute(text("""
        WITH changes AS (
          SELECT task_id, status, happened_at,
                 lag(status) OVER (PARTITION BY task_id ORDER BY happened_at, id) AS previous
          FROM task_events
        ) SELECT task_id FROM changes WHERE status='Cancelled' AND previous IS DISTINCT FROM status
          AND happened_at>=:start AND happened_at<:end
    """), params):
        add("Task activity", "Cancelled", e.task_id)
    return dict(month=month, timezone=zone.key, today=today, groups={
        group: {label: sorted(ids) for label, ids in rows.items()} for group, rows in groups.items()
    })


def report_csv(report):
    out = io.StringIO()
    writer = csv.writer(out)
    writer.writerow(["Period", "Timezone", "Group", "Metric", "Count", "Record IDs"])
    for group, rows in report["groups"].items():
        period = str(report["today"]) if group.startswith("Current ") else report["month"]
        for label, ids in rows.items():
            safe = "'" + label if label.lstrip().startswith(("=", "+", "-", "@")) else label
            writer.writerow([period, report["timezone"], group, safe, len(ids), " ".join(ids)])
    return out.getvalue().encode("utf-8-sig")
