from datetime import date, timedelta

import pytest

from app.task_indicators import TaskIndicators, TaskStatus, task_indicators

TODAY = date(2026, 12, 31)


def flags(status, **options):
    return task_indicators(status=status, today=TODAY, assigned=False,
                           last_activity=TODAY - timedelta(days=14), **options)


@pytest.mark.parametrize("offset,soon", [(-1, False), (0, True), (7, True), (8, False)])
def test_deadline_window(offset, soon):
    result = flags(TaskStatus.BLOCKED, deadline=TODAY + timedelta(days=offset), follow_up=TODAY)
    assert result.overdue == (offset < 0)
    assert result.due_soon == soon
    assert not result.waiting_follow_up_due


def test_waiting_indicators_overlap():
    result = flags(TaskStatus.WAITING, deadline=TODAY - timedelta(days=1), follow_up=TODAY)
    assert result == TaskIndicators(overdue=True, stale=True, waiting_follow_up_due=True,
                                    unassigned=True)


def test_unscheduled_with_custom_threshold():
    assert flags(TaskStatus.IN_PROGRESS, stale_days=15) == TaskIndicators(unassigned=True)


@pytest.mark.parametrize("status", [TaskStatus.COMPLETED, TaskStatus.CANCELLED])
def test_closed_work(status):
    assert flags(status, deadline=TODAY - timedelta(days=1)) == TaskIndicators()
