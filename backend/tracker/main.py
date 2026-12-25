"""EIDC local preview API. Demo identities are available only with explicit opt-in."""
import secrets
import time
from difflib import SequenceMatcher
from pathlib import Path

from fastapi import Depends, FastAPI, Header, HTTPException, Request
from fastapi.staticfiles import StaticFiles
from fastapi.responses import Response
from tracker.profile_pdf import render_profile, preview_bundle
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import text
from starlette.middleware.trustedhost import TrustedHostMiddleware

from tracker.db import engine
from tracker import auth
from tracker.auth import database
from tracker.decks import load_deck, read_pdf, save_deck
from tracker.tasks import Task, save_task, task_workspace, CATEGORIES
from tracker import workflow
from tracker.reports import monthly_report, report_csv
from zoneinfo import ZoneInfo

app = FastAPI(docs_url=None, redoc_url=None, openapi_url=None)
app.add_middleware(TrustedHostMiddleware, allowed_hosts=["localhost", "127.0.0.1", "testserver"])
sessions = {}
ADMIN = "Administrator"
OWNER = "Record Owner"
STAGES = ["Unknown", "Idea", "Research", "Proof of Concept", "Prototype", "MVP", "Pilot", "Launched", "Scaling"]
STATUSES = ["Discovered", "Verification Pending", "Not Approached", "Contacted",
            "Founder Interested", "Initial Assessment", "Support in Progress",
            "Incubation Application in Progress", "Under Incubation Review",
            "Incubated", "On Hold", "Referred", "Closed"]
VERIFICATION = ["Unverified", "Partially verified", "Verified"]


app.include_router(auth.router)


@app.middleware("http")
async def private_api(request: Request, call_next):
    response = await call_next(request)
    if request.url.path.startswith("/api/"):
        response.headers["Cache-Control"] = "private, no-store"
    return response


def demo_only(db):
    if not auth.demo(db):
        raise HTTPException(403, "Local preview disabled")


@app.get("/api/demo")
def identities(db=Depends(database)):
    demo_only(db)
    return db.execute(text("SELECT id,name,role FROM members WHERE active AND demo ORDER BY id")).mappings().all()


@app.post("/api/demo/{member}")
def login(member: int, db=Depends(database)):
    demo_only(db)
    version = db.scalar(text("SELECT version FROM members WHERE id=:id AND active AND demo"), {"id": member})
    if not version:
        raise HTTPException(403)
    token = secrets.token_urlsafe(32)
    sessions[token] = (member, version, time.monotonic() + 3600)
    return {"token": token}


def actor(request: Request, authorization: str = Header(""), db=Depends(database)):
    if not auth.demo(db):
        return auth.current_user(db, request)
    token = authorization.removeprefix("Bearer ")
    member, version, expires = sessions.get(token, (None, None, 0))
    if time.monotonic() >= expires:
        sessions.pop(token, None)
        raise HTTPException(401)
    user = db.execute(text("SELECT id,name,role FROM members WHERE active AND demo AND id=:id AND version=:version"),
                      {"id": member, "version": version}).mappings().first()
    if not user:
        raise HTTPException(401)
    return user


@app.post("/api/logout")
def logout(request: Request, response: Response, authorization: str = Header(""), db=Depends(database)):
    if not auth.demo(db):
        auth.check_browser(request)
        db.execute(text("DELETE FROM auth_sessions WHERE digest=:digest"),
                   dict(digest=auth.digest(request.cookies.get(auth.COOKIE,""))))
        response.delete_cookie(auth.COOKIE, path="/api", httponly=True, samesite="strict",
                               secure=request.url.scheme=="https")
    sessions.pop(authorization.removeprefix("Bearer "), None)
    return {"ok": True}


def can_edit(user, row):
    return user.role == ADMIN or (user.role == OWNER and row.owner == user.id)


def administrator(user=Depends(actor)):
    if user.role != ADMIN:
        raise HTTPException(403, "Administrator access required.")
    return user


@app.post("/api/team/{member_id}/invite")
def invitation(member_id: int, user=Depends(administrator), db=Depends(database)):
    if auth.demo(db):
        raise HTTPException(403)
    return auth.invite(db, user.id, member_id)


@app.post("/api/team")
def add_member(member: workflow.Member, user=Depends(administrator), db=Depends(database)):
    return workflow.save_member(db, user.id, member, demo=auth.demo(db))


@app.put("/api/team/{member_id}")
def edit_member(member_id: int, member: workflow.Member, user=Depends(administrator), db=Depends(database)):
    return workflow.save_member(db, user.id, member, member_id)


@app.put("/api/settings")
def edit_rules(config: workflow.Rules, user=Depends(administrator), db=Depends(database)):
    return workflow.save_rules(db, user.id, config, CATEGORIES)


@app.get("/api/startups/{startup_id}/history")
def startup_history(startup_id: str, user=Depends(actor), db=Depends(database)):
    startup = db.execute(text("SELECT owner FROM startups WHERE id=:id"), dict(id=startup_id)).first()
    if not startup:
        raise HTTPException(404)
    zone = ZoneInfo(workflow.rules(db).timezone)
    events = db.execute(text("""
        SELECT h.*, m.name AS actor_name FROM (
            SELECT id, happened_at, actor, fields, status, verification, NULL AS task_id
            FROM startup_events WHERE startup_id=:id
            UNION ALL
            SELECT e.id, e.happened_at, e.actor, e.fields, e.status, NULL, e.task_id
            FROM task_events e JOIN tasks t ON t.id=e.task_id WHERE t.startup_id=:id
        ) h JOIN members m ON m.id=h.actor ORDER BY happened_at DESC, h.id DESC
    """), dict(id=startup_id)).mappings()
    result = []
    for event in events:
        fields = [f for f in event.fields if f != "contact" or can_edit(user, startup)]
        if fields:
            result.append(dict(event, fields=fields, at=event.happened_at.astimezone(zone).strftime("%d %b %Y · %H:%M")))
    return result


@app.get("/api/reports/monthly")
def monthly(month: str, user=Depends(actor), db=Depends(database)):
    return monthly_report(db, month)


@app.get("/api/reports/monthly.csv")
def export_month(month: str, user=Depends(administrator), db=Depends(database)):
    return Response(report_csv(monthly_report(db, month)), media_type="text/csv",
                    headers={"Cache-Control": "private, no-store",
                             "Content-Disposition": f'attachment; filename="EIDC-{month}.csv"'})


@app.get("/api/workspace")
def workspace(user=Depends(actor), db=Depends(database)):
    rows = db.execute(text("""
        SELECT s.*, m.name AS owner_name FROM startups s JOIN members m ON m.id=s.owner
        ORDER BY s.updated_at DESC, s.id
    """)).mappings()
    config = workflow.rules(db)
    zone = ZoneInfo(config.timezone)
    records = []
    for row in rows:
        editable = can_edit(user, row)
        data = dict(row, editable=editable, registered_on=row.created_at.astimezone(zone).date(),
                    updated_on=row.updated_at.astimezone(zone).date())
        if not editable:
            del data["contact"]
        records.append(data)
    return {**task_workspace(db, user, config), "settings": config, "demo": auth.demo(db),
            **(workflow.administration(db, config) if user.role == ADMIN else {}), "user": user, "startups": records, "stages": STAGES, "statuses": STATUSES,
            "verification": VERIFICATION, "owners": db.execute(text("""
            SELECT id,name FROM members WHERE active AND role IN ('Administrator','Record Owner')
            ORDER BY name""")).mappings().all()}


class Profile(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True, str_max_length=4000)
    name: str = Field(min_length=1, max_length=150)
    owner: int
    founder: str = ""
    contact: str = ""
    department: str = ""
    problem: str = ""
    solution: str = ""
    support: str = ""
    stage: str = "Unknown"
    verification: str = "Unverified"
    status: str = "Discovered"
    version: int | None = None
    reviewed: list[str] = []


def normalized(name):
    return ''.join(c for c in name.casefold() if c.isalnum())


@app.post("/api/startups")
@app.put("/api/startups/{startup_id}")
def save(profile: Profile, startup_id: str | None = None, user=Depends(actor), db=Depends(database)):
    values = profile.model_dump(exclude={"version", "reviewed"})
    if profile.stage not in STAGES or profile.status not in STATUSES or profile.verification not in VERIFICATION:
        raise HTTPException(422, "Choose a valid stage and status.")
    if user.role not in (ADMIN, OWNER):
        raise HTTPException(403)
    db.execute(text("LOCK TABLE startups IN SHARE ROW EXCLUSIVE MODE"))
    old = None
    if startup_id:
        old = db.execute(text("SELECT * FROM startups WHERE id=:id"), {"id": startup_id}).mappings().first()
        if not old:
            raise HTTPException(404)
        if not can_edit(user, old):
            raise HTTPException(403)
        if old.version != profile.version:
            raise HTTPException(409, "Profile changed. Refresh the list before editing.")
    if user.role != ADMIN and (profile.owner != user.id or profile.status != (old.status if old else "Discovered")):
        raise HTTPException(403)
    if not db.scalar(text("""SELECT id FROM members WHERE active AND id=:id
                          AND role IN ('Administrator','Record Owner') FOR SHARE"""), {"id": profile.owner}):
        raise HTTPException(422, "Select an active record owner.")
    if not old or old.name != profile.name:
        matches = [dict(r) for r in db.execute(text("SELECT id,name FROM startups")).mappings()
                   if r.id != startup_id and r.id not in profile.reviewed and
                   SequenceMatcher(None, normalized(r.name), normalized(profile.name)).ratio() >= .82]
        if matches:
            raise HTTPException(409, {"matches": matches})
    fields = [k for k in values if not old or old[k] != values[k]]
    if not fields:
        return {"id": startup_id}
    # Column names come exclusively from the fixed Profile schema.
    if old:
        assignments = ", ".join(f"{k}=:{k}" for k in fields)
        query = f"""UPDATE startups SET {assignments},updated_at=now(),updated_by=:actor,
                    version=version+1 WHERE id=:id RETURNING id"""
    else:
        columns = ", ".join(fields)
        params = ", ".join(":" + k for k in fields)
        query = f"""INSERT INTO startups ({columns},created_by,updated_by)
                    VALUES ({params},:actor,:actor) RETURNING id"""
    saved = db.scalar(text(query), dict(values, actor=user.id, id=startup_id))
    db.execute(text("""INSERT INTO startup_events(startup_id,actor,fields,status,verification)
                       VALUES (:id,:actor,:fields,:status,:verification)"""),
               dict(id=saved, actor=user.id, fields=fields, status=profile.status,
                    verification=profile.verification))
    return {"id": saved}


@app.post("/api/tasks", status_code=201)
def create_task(task: Task, user=Depends(actor), db=Depends(database)):
    return save_task(db, user, task)


@app.put("/api/tasks/{task_id}")
def update_task(task_id: str, task: Task, user=Depends(actor), db=Depends(database)):
    return save_task(db, user, task, task_id)


@app.get("/api/tasks/{task_id}/history")
def task_history(task_id: str, user=Depends(actor), db=Depends(database)):
    zone = ZoneInfo(workflow.rules(db).timezone)
    events = db.execute(text("""SELECT e.*,m.name AS actor_name FROM task_events e
        JOIN members m ON m.id=e.actor WHERE e.task_id=:id ORDER BY e.id DESC"""),
        {"id": task_id}).mappings().all()
    return [dict(e, happened_on=e.happened_at.astimezone(zone).date()) for e in events]


def profile_document(startup_id: str, user=Depends(actor), db=Depends(database)):
    result=db.execute(text("""SELECT s.*,m.name AS owner_name FROM startups s
        JOIN members m ON s.owner=m.id WHERE s.id=:id"""),{"id":startup_id}).mappings().first()
    if result is None:
        raise HTTPException(404, "Startup not found.")
    startup=dict(result)
    if not can_edit(user,result):
        startup.pop("contact",None)
    tasks=db.execute(text("""SELECT t.*,m.name AS assignee_name FROM tasks t
        JOIN members m ON t.assignee=m.id WHERE t.startup_id=:id
        ORDER BY (t.status IN ('Completed','Cancelled')),t.deadline NULLS LAST,t.id"""),
        {"id":startup_id}).mappings().all()
    members=dict(db.execute(text("SELECT id,name FROM members")).all())
    return render_profile(startup,tasks,members,ZoneInfo(workflow.rules(db).timezone))


@app.get("/api/startups/{startup_id}/profile-preview")
def profile_preview(response: Response, document: bytes = Depends(profile_document)):
    response.headers["Cache-Control"] = "private, no-store"
    return preview_bundle(document)


@app.get("/api/startups/{startup_id}/profile.pdf")
def profile_pdf(startup_id: str, document: bytes = Depends(profile_document)):
    return Response(document,media_type="application/pdf",
                    headers={"Cache-Control":"private, no-store",
                             "Content-Disposition":f'attachment; filename="{startup_id}.pdf"'})


def deck_editor(startup_id: str, user=Depends(actor), db=Depends(database)):
    row = db.execute(text("SELECT owner FROM startups WHERE id=:id FOR SHARE"),
                     dict(id=startup_id)).first()
    if row is None:
        raise HTTPException(404, "Startup not found")
    if not can_edit(user, row):
        raise HTTPException(403, "Pitch deck access restricted")
    return user


@app.get("/api/startups/{startup_id}/pitch-deck")
def pitch_deck(startup_id: str, response: Response, user=Depends(deck_editor), db=Depends(database)):
    response.headers["Cache-Control"] = "private, no-store"
    return load_deck(db, startup_id)


@app.put("/api/startups/{startup_id}/pitch-deck")
def upload_deck(startup_id: str, version: int, user=Depends(deck_editor),
                document: bytes = Depends(read_pdf), db=Depends(database)):
    return save_deck(db, startup_id, user.id, version, document)


web = Path(__file__).resolve().parents[2] / "flutter_app/build/web"
if web.is_dir():
    app.mount("/", StaticFiles(directory=web, html=True))
