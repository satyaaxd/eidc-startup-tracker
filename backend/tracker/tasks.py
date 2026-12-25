from dataclasses import asdict
from datetime import date, datetime
from zoneinfo import ZoneInfo

from fastapi import HTTPException
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import text

from app.task_indicators import TaskStatus, task_indicators

ZONE = ZoneInfo("Asia/Kolkata")
CATEGORIES = [
    "Startup Discovery", "Startup Verification", "Founder Outreach", "Founder Follow-up",
    "Startup Assessment", "Documentation", "Registration Support", "DPIIT Guidance",
    "Mentor Identification", "Mentor Connect", "Opportunity / Programme Referral",
    "Market / Customer Validation Support", "Incubation Application",
    "Incubation Review Coordination", "Onboarding", "Progress Review", "Other",
]
PRIORITIES = ["Low", "Medium", "High", "Urgent"]
WRITERS = ("Administrator", "Record Owner", "Team Member")


class Task(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True, str_max_length=4000)
    startup_id: str = Field(min_length=1, max_length=64)
    assignee: int = Field(gt=0, le=2147483647)
    category: str
    description: str = Field(min_length=1, max_length=500)
    priority: str
    status: TaskStatus
    next_action: str = ""
    deadline: date | None = None
    unscheduled_reason: str = ""
    current_update: str = ""
    start_date: date | None = None
    completed_date: date | None = None
    progress_level: str = ""
    waiting_on: str = ""
    follow_up: date | None = None
    remarks: str = ""
    cancellation_reason: str = ""
    version: int | None = None

    def check(self, config):
        if self.category not in CATEGORIES + config.extra_categories or self.priority not in PRIORITIES:
            raise HTTPException(422, "Choose a work category and priority.")
        if self.status not in (TaskStatus.COMPLETED, TaskStatus.CANCELLED):
            if not self.next_action:
                raise HTTPException(422, "Enter the next action.")
            if not self.deadline and not self.unscheduled_reason:
                raise HTTPException(422, "Set a deadline or explain why this task is unscheduled.")
        if self.status == TaskStatus.WAITING and not self.waiting_on:
            raise HTTPException(422, "Specify who or what you are waiting on.")
        if self.status == TaskStatus.BLOCKED and not self.remarks:
            raise HTTPException(422, "Describe the blocker.")
        if self.status == TaskStatus.CANCELLED and not self.cancellation_reason:
            raise HTTPException(422, "Give a cancellation reason.")
        if self.status == TaskStatus.COMPLETED:
            if not self.completed_date:
                raise HTTPException(422, "Choose a completion date.")
            if self.completed_date > datetime.now(ZoneInfo(config.timezone)).date() or (
                    self.start_date and self.completed_date < self.start_date):
                raise HTTPException(422, "Completion must be on or after start and no later than today.")
        elif self.completed_date:
            raise HTTPException(422, "Only completed tasks can have a completion date.")
        if self.deadline and self.unscheduled_reason:
            raise HTTPException(422, "Use a deadline or an unscheduled reason, not both.")


def can_manage(user, owner):
    return user.role == "Administrator" or (user.role == "Record Owner" and user.id == owner)


def can_write(user, owner, assignee):
    return can_manage(user, owner) or (user.role in WRITERS and user.id == assignee)


def task_workspace(db, user, config):
    zone = ZoneInfo(config.timezone)
    today = datetime.now(ZoneInfo(config.timezone)).date()
    records = []
    rows = db.execute(text("""
        SELECT t.*,s.is_sample,s.name AS startup_name,s.owner AS startup_owner,m.name AS assignee_name
        FROM tasks t JOIN startups s ON t.startup_id=s.id JOIN members m ON m.id=t.assignee
        ORDER BY (t.status IN ('Completed','Cancelled')), t.deadline NULLS LAST, t.updated_at DESC
    """)).mappings()
    for row in rows:
        flags = task_indicators(status=TaskStatus(row.status), today=today,
                                last_activity=row.updated_at.astimezone(zone).date(), stale_days=config.stale_days,
                                assigned=True, deadline=row.deadline, follow_up=row.follow_up)
        records.append(dict(row, flags=asdict(flags), created_on=row.created_at.astimezone(zone).date(),
                            updated_on=row.updated_at.astimezone(zone).date(),
                            editable=can_write(user, row.startup_owner, row.assignee)))
    people = db.execute(text("""SELECT id,name FROM members
        WHERE active AND role IN ('Administrator','Record Owner','Team Member') ORDER BY name"""))
    return dict(tasks=records, assignees=people.mappings().all(), categories=CATEGORIES + config.extra_categories,
                priorities=PRIORITIES, task_statuses=[s.value for s in TaskStatus],
                today=today, can_add_tasks=user.role in WRITERS)


def save_task(db, user, task, task_id=None):
    if user.role not in WRITERS:
        raise HTTPException(403)
    config = db.execute(text("SELECT * FROM workflow_settings FOR SHARE")).one()
    task.check(config)
    owner = db.scalar(text("SELECT owner FROM startups WHERE id=:id FOR SHARE"),
                      {"id": task.startup_id})
    if owner is None:
        raise HTTPException(422, "Select an existing startup.")
    old = None
    if task_id is not None:
        old = db.execute(text("SELECT * FROM tasks WHERE id=:id FOR UPDATE"),
                         {"id": task_id}).mappings().first()
        if not old:
            raise HTTPException(404, "Task not found.")
        if old.startup_id != task.startup_id:
            raise HTTPException(422, "The startup link is permanent.")
        if not can_write(user, owner, old.assignee):
            raise HTTPException(403)
        if old.version != task.version:
            raise HTTPException(409, "Task changed. Close and refresh before editing again.")
    if not can_write(user, owner, task.assignee):
        raise HTTPException(403, "You can only assign this task to yourself.")
    if not db.scalar(text("""SELECT id FROM members WHERE active AND id=:id AND
                     role IN ('Administrator','Record Owner','Team Member') FOR SHARE"""),
                     {"id": task.assignee}):
        raise HTTPException(422, "Choose an active task owner.")
    values = task.model_dump(exclude={"version"})
    values["status"] = task.status.value
    fields = [k for k in values if not old or old[k] != values[k]]
    if not fields:
        return {"id": task_id}
    # Only fixed Task model keys can become SQL column names.
    if old:
        changes = ", ".join(f"{k}=:{k}" for k in fields)
        sql = f"""UPDATE tasks SET {changes},updated_by=:actor,updated_at=now(),
                  version=version+1 WHERE id=:id RETURNING id"""
    else:
        names = ", ".join(fields)
        params = ", ".join(":" + k for k in fields)
        sql = f"""INSERT INTO tasks ({names},created_by,updated_by)
                  VALUES ({params},:actor,:actor) RETURNING id"""
    saved = db.scalar(text(sql), dict(values, actor=user.id, id=task_id))
    db.execute(text("""INSERT INTO task_events
        (task_id,actor,fields,status,current_update,cancellation_reason)
        VALUES (:id,:actor,:fields,:status,:current_update,:cancellation_reason)"""),
        dict(values, id=saved, actor=user.id, fields=fields))
    return {"id": saved}
