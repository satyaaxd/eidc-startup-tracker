from zoneinfo import ZoneInfo, available_timezones

from fastapi import HTTPException
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import text

ROLES = ["Administrator", "Record Owner", "Team Member", "Reviewer", "Read-only"]
ZONES = sorted(available_timezones() - {"localtime", "Factory"})


class Member(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)
    name: str = Field(min_length=1, max_length=80)
    role: str
    active: bool
    version: int = 0


class Rules(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)
    timezone: str
    stale_days: int = Field(ge=1, le=365)
    extra_categories: list[str] = Field(max_length=100)
    version: int


def rules(db):
    return db.execute(text("SELECT timezone, stale_days, extra_categories, version FROM workflow_settings")).mappings().one()


def administration(db, settings):
    team = db.execute(text("""SELECT id,name,role,active,version,
        EXISTS(SELECT FROM credentials WHERE member=members.id) AS enrolled FROM members
        ORDER BY active DESC, name, id""")).mappings().all()
    history = db.execute(text("""SELECT e.summary, m.name, e.happened_at
        FROM admin_events e JOIN members m ON m.id=e.actor ORDER BY e.id DESC LIMIT 50""")).mappings()
    zone = ZoneInfo(settings.timezone)
    return dict(team=team, roles=ROLES, timezones=ZONES, admin_history=[
        dict(row, at=row.happened_at.astimezone(zone).strftime("%d %b %Y · %H:%M"))
        for row in history])


def audit(db, actor, summary):
    db.execute(text("INSERT INTO admin_events(actor,summary) VALUES (:actor,:summary)"),
               dict(actor=actor, summary=summary))
    return {"saved": True}


def save_member(db, actor, member, member_id=None, demo=False):
    if member.role not in ROLES:
        raise HTTPException(422, "Select a valid role.")
    if member_id == actor:
        raise HTTPException(403, "Another administrator must edit your account.")
    params = dict(member.model_dump(), id=member_id)
    db.execute(text("LOCK TABLE members IN SHARE ROW EXCLUSIVE MODE"))
    if db.scalar(text("""SELECT 1 FROM members WHERE lower(name)=lower(:name)
                      AND id <> :existing"""), dict(name=member.name, existing=member_id or 0)):
        raise HTTPException(409, "This name is already in use.")
    if member_id is None:
        db.execute(text("""INSERT INTO members(name,role,active,demo)
                        VALUES (:name,:role,:active,:demo)"""), dict(params, demo=demo))
        action = "Added"
    else:
        old = db.execute(text("SELECT * FROM members WHERE id=:id FOR UPDATE"), params).first()
        if not old:
            raise HTTPException(404, "Member not found.")
        if old.version != member.version:
            raise HTTPException(409, "Member changed. Refresh and try again.")
        if not member.active or member.role not in ROLES[:2]:
            if db.scalar(text("SELECT 1 FROM startups WHERE owner=:id LIMIT 1"), params):
                raise HTTPException(409, "Reassign this member’s startups first.")
        if not member.active or member.role not in ROLES[:3]:
            if db.scalar(text("""SELECT 1 FROM tasks WHERE assignee=:id
                              AND status NOT IN ('Completed','Cancelled') LIMIT 1"""), params):
                raise HTTPException(409, "Reassign this member’s open tasks first.")
        db.execute(text("""UPDATE members SET name=:name,role=:role,active=:active,
                        version=version+1 WHERE id=:id"""), params)
        action = f"Updated {old.name} ({old.role}) to"
    state = "active" if member.active else "inactive"
    return audit(db, actor, f"{action} {member.name} · {member.role} · {state}")


def save_rules(db, actor, config, defaults):
    if config.timezone not in ZONES:
        raise HTTPException(422, "Select a reporting timezone.")
    categories = defaults + config.extra_categories
    if (any(not c or len(c) > 80 for c in categories)
            or len(set(c.casefold() for c in categories)) != len(categories)):
        raise HTTPException(422, "Use unique categories of 1–80 characters.")
    old = db.execute(text("SELECT * FROM workflow_settings FOR UPDATE")).one()
    if config.version != old.version:
        raise HTTPException(409, "Settings changed. Refresh and try again.")
    for name in set(old.extra_categories) - set(config.extra_categories):
        if db.scalar(text("SELECT 1 FROM tasks WHERE category=:name LIMIT 1"), dict(name=name)):
            raise HTTPException(409, f"Keep the category “{name}” because tasks use it.")
    db.execute(text("""UPDATE workflow_settings SET timezone=:timezone,stale_days=:stale_days,
        extra_categories=:extra_categories,version=version+1"""), config.model_dump())
    return audit(db, actor, f"Reporting in {config.timezone} · stale after {config.stale_days} days · "
                 f"{len(config.extra_categories)} custom categories")
