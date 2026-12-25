"""Calendar dates must already be in the team's reporting timezone."""

from dataclasses import dataclass
from datetime import date
from enum import Enum


class TaskStatus(str, Enum):
    NOT_STARTED = "Not Started"
    IN_PROGRESS = "In Progress"
    WAITING = "Waiting"
    BLOCKED = "Blocked"
    COMPLETED = "Completed"
    CANCELLED = "Cancelled"


@dataclass(frozen=True)
class TaskIndicators:
    overdue: bool = False
    due_soon: bool = False
    stale: bool = False
    waiting_follow_up_due: bool = False
    unassigned: bool = False


def task_indicators(
    *,
    status: TaskStatus,
    today: date,
    last_activity: date,
    assigned: bool,
    deadline: date | None = None,
    follow_up: date | None = None,
    stale_days: int = 14,
) -> TaskIndicators:
    if stale_days < 1:
        raise ValueError("Stale threshold must be positive")
    if status in (TaskStatus.COMPLETED, TaskStatus.CANCELLED):
        return TaskIndicators()
    return TaskIndicators(
        overdue=deadline is not None and deadline < today,
        due_soon=deadline is not None and 0 <= (deadline - today).days <= 7,
        stale=(today - last_activity).days >= stale_days,
        waiting_follow_up_due=(
            status == TaskStatus.WAITING and follow_up is not None and follow_up <= today
        ),
        unassigned=not assigned,
    )
