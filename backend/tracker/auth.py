"""Local email/password authentication. No public registration."""
import hashlib
import os
import re
import secrets
from threading import BoundedSemaphore

from fastapi import APIRouter, Depends, HTTPException, Request, Response
from fastapi.responses import JSONResponse
from pydantic import BaseModel, ConfigDict, SecretStr
from sqlalchemy import text

from tracker.db import engine
from google.oauth2 import id_token
from google.auth.transport.requests import Request as GoogleRequest
from google.auth.exceptions import GoogleAuthError
from tracker.workflow import audit

router = APIRouter()
COOKIE = "eidc_session"
slots = BoundedSemaphore(2)


def database():
    with engine.begin() as conn:
        yield conn


def initialized(db):
    return bool(db.scalar(text("SELECT EXISTS (SELECT FROM credentials)")))


def local(db):
    return engine.url.host == "127.0.0.1" and engine.url.port == 15432


def demo(db):
    return local(db) and os.getenv("EIDC_LOCAL_DEMO") == "1" and not initialized(db)


def setup_allowed(request, db):
    return (local(db) and os.getenv("EIDC_ALLOW_SETUP") == "1"
            and request.client and request.client.host in ("127.0.0.1", "::1")
            and request.url.hostname in ("127.0.0.1", "localhost")
            and not initialized(db))


def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()


def derive(password, salt):
    with slots:
        return hashlib.scrypt(password.encode(), salt=bytes.fromhex(salt),
                              n=2**15, r=8, p=3, maxmem=64*1024**2).hex()


def encode(password):
    if not 15 <= len(password) <= 256:
        raise HTTPException(422, "Use a password of 15–256 characters.")
    salt = secrets.token_hex(16)
    return salt + ":" + derive(password, salt)


def verify(password, encoded):
    salt, expected = encoded.split(":") if encoded else ("00"*16, "00"*64)
    return secrets.compare_digest(derive(password, salt), expected) and bool(encoded)


def check_browser(request: Request):
    if request.headers.get("x-eidc-client") != "web":
        raise HTTPException(403, "Use the tracker sign-in page.")
    if request.headers.get("origin", str(request.base_url).rstrip("/")) != str(request.base_url).rstrip("/"):
        raise HTTPException(403, "Invalid request origin.")
    if request.url.scheme != "https" and request.url.hostname not in ("127.0.0.1", "localhost", "testserver"):
        raise HTTPException(403, "HTTPS required.")


def current_user(db, request):
    token = request.cookies.get(COOKIE)
    if not token:
        raise HTTPException(401)
    check_browser(request)
    row = db.execute(text("""SELECT m.id,m.name,m.role,c.password_hash IS NOT NULL AS has_password FROM auth_sessions s
        JOIN credentials c ON c.member=s.member
        JOIN members m ON s.member=m.id AND s.version=m.version
        WHERE m.active AND s.digest=:digest AND s.expires>now()"""),
        dict(digest=digest(token))).mappings().first()
    if not row:
        raise HTTPException(401)
    return row


def issue(db, request, response, member):
    db.execute(text("DELETE FROM auth_sessions WHERE expires<=now() OR digest=:old"),
               dict(old=digest(request.cookies.get(COOKIE, ""))))
    token = secrets.token_urlsafe(32)
    db.execute(text("""INSERT INTO auth_sessions(digest,member,version,expires)
        SELECT :digest,id,version,now()+interval '8 hours' FROM members WHERE id=:id AND active"""),
        dict(digest=digest(token), id=member))
    response.set_cookie(COOKIE, token, httponly=True, secure=request.url.scheme=="https",
                        samesite="strict", path="/api", max_age=28800)
    return {"signed_in": True}


class Login(BaseModel):
    model_config = ConfigDict(extra="forbid", hide_input_in_errors=True)
    email: str
    password: SecretStr


class Enroll(Login):
    name: str = ""
    code: SecretStr | None = None


@router.get("/api/auth/status")
def status(request: Request, response: Response, db=Depends(database)):
    result = {"demo": demo(db), "setup": bool(setup_allowed(request, db)) and not demo(db)}
    client, domains = google_config()
    if client and domains and not result["demo"]:
        secret = request.cookies.get("eidc_google") or secrets.token_urlsafe(32)
        response.set_cookie("eidc_google", secret, path="/api/auth", max_age=900,
                            httponly=True, secure=request.url.scheme=="https", samesite="strict")
        result["google"] = dict(client=client, domains=sorted(domains), nonce=digest(secret))
    return result


def throttled(db, request, email):
    db.execute(text("DELETE FROM login_limits WHERE expires<=now()"))
    for key, limit in (("ip:"+request.client.host, 60), ("email:"+email, 8)):
        attempts = db.scalar(text("""INSERT INTO login_limits VALUES (:key,1,now()+interval '10 minutes')
            ON CONFLICT (bucket) DO UPDATE SET attempts=login_limits.attempts+1 RETURNING attempts"""),
            dict(key=digest(key)))
        if attempts > limit:
            return True
    return False


@router.post("/api/auth/login", dependencies=[Depends(check_browser)])
def login(payload: Login, request: Request, response: Response, db=Depends(database)):
    email = payload.email.strip().lower()
    if throttled(db, request, email):
        return JSONResponse({"detail":"Too many attempts. Try again in ten minutes."}, 429)
    row = db.execute(text("""SELECT c.password_hash,m.id FROM credentials c
        JOIN members m ON c.member=m.id WHERE c.email=:email AND m.active FOR SHARE"""),
        dict(email=email)).first()
    password = payload.password.get_secret_value()
    if len(password)>256 or not verify(password, row.password_hash if row else None):
        return JSONResponse({"detail":"Email or password is incorrect."}, 401)
    db.execute(text("DELETE FROM login_limits WHERE bucket=:key"),dict(key=digest("email:"+email)))
    db.execute(text("UPDATE login_limits SET attempts=attempts-1 WHERE bucket=:key"),dict(key=digest("ip:"+request.client.host)))
    return issue(db, request, response, row.id)


@router.post("/api/auth/enroll", dependencies=[Depends(check_browser)])
def enroll(payload: Enroll, request: Request, response: Response, db=Depends(database)):
    email = payload.email.strip().lower()
    if len(email)>254 or not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email):
        raise HTTPException(422, "Enter a valid email address.")
    return register(db, request, response, email, payload.name, payload.code, payload.password)


def register(db, request, response, email, name, code, password=None, subject=None):
    db.execute(text("LOCK TABLE credentials IN SHARE ROW EXCLUSIVE MODE"))
    if code:
        member = db.scalar(text("""SELECT m.id FROM invitations i JOIN members m ON i.member=m.id
            WHERE m.active AND i.version=m.version AND i.digest=:code AND i.expires>now() FOR UPDATE"""),
            dict(code=digest(code.get_secret_value().strip())))
        if not member:
            raise HTTPException(403, "Invitation invalid or expired.")
    else:
        if not setup_allowed(request, db) or demo(db):
            raise HTTPException(403, "Setup is closed. Sign in or use an invitation.")
        if not 1 <= len(name.strip()) <= 80:
            raise HTTPException(422, "Enter your name.")
        member = None
    if db.scalar(text("SELECT 1 FROM credentials WHERE email=:email"), dict(email=email)):
        raise HTTPException(409, "This email is already registered.")
    encoded = encode(password.get_secret_value()) if password else None
    if member is None:
        member = db.scalar(text("""INSERT INTO members(name,role,demo)
            VALUES (:name,'Administrator',false) RETURNING id"""),dict(name=name.strip()))
    db.execute(text("INSERT INTO credentials(member,email,password_hash,google_sub) VALUES (:member,:email,:encoded,:subject)"),
               dict(member=member,email=email,encoded=encoded,subject=subject))
    db.execute(text("DELETE FROM invitations WHERE member=:member"),dict(member=member))
    audit(db, member, "Account activated")
    return issue(db, request, response, member)


def invite(db, actor, member):
    code = secrets.token_urlsafe(24)
    row = db.execute(text("""SELECT id,name,version FROM members WHERE id=:id AND active
        AND NOT EXISTS (SELECT FROM credentials WHERE member=:id) FOR UPDATE"""),dict(id=member)).first()
    if not row:
        raise HTTPException(409, "Choose an active member without a login.")
    db.execute(text("""INSERT INTO invitations(digest,member,version,expires)
        VALUES (:digest,:id,:version,now()+interval '24 hours') ON CONFLICT(member)
        DO UPDATE SET digest=excluded.digest,version=excluded.version,expires=excluded.expires"""),
        dict(digest=digest(code),id=member,version=row.version))
    audit(db, actor, "Issued an invitation for " + row.name)
    return {"code":code}


class PasswordChange(BaseModel):
    model_config = ConfigDict(extra="forbid", hide_input_in_errors=True)
    current: SecretStr
    replacement: SecretStr


@router.post("/api/auth/password")
def change_password(payload: PasswordChange, request: Request, response: Response, db=Depends(database)):
    user = current_user(db, request)
    row = db.execute(text("SELECT * FROM credentials WHERE member=:id FOR UPDATE"),
                     dict(id=user.id)).first()
    if throttled(db, request, row.email):
        return JSONResponse({"detail":"Too many attempts. Try again in ten minutes."}, 429)
    if not verify(payload.current.get_secret_value(), row.password_hash):
        return JSONResponse({"detail":"The current password is incorrect."}, 403)
    new = payload.replacement.get_secret_value()
    if new == payload.current.get_secret_value():
        raise HTTPException(422, "Choose a different password.")
    db.execute(text("UPDATE credentials SET password_hash=:encoded WHERE member=:id"),
               dict(encoded=encode(new),id=user.id))
    db.execute(text("DELETE FROM auth_sessions WHERE member=:id"),dict(id=user.id))
    db.execute(text("DELETE FROM login_limits WHERE bucket=:key"),dict(key=digest("email:"+row.email)))
    audit(db, user.id, "Changed password")
    return issue(db, request, response, user.id)


def google_config():
    client = os.environ.get("EIDC_GOOGLE_CLIENT_ID", "").strip()
    domains = {d.strip().lower().lstrip("@") for d in os.environ.get("EIDC_GOOGLE_DOMAINS", "").split(",") if d.strip()}
    if not re.fullmatch(r"[a-zA-Z0-9-]+\.apps\.googleusercontent\.com", client):
        return None, set()
    return client, domains


class GoogleLogin(BaseModel):
    model_config = ConfigDict(extra="forbid", hide_input_in_errors=True)
    credential: SecretStr
    code: SecretStr | None = None
    setup: bool = False
    password: SecretStr | None = None


@router.post("/api/auth/google", dependencies=[Depends(check_browser)])
def google_login(payload: GoogleLogin, request: Request, response: Response, db=Depends(database)):
    client, domains = google_config()
    secret = request.cookies.get("eidc_google")
    if not client or not domains or demo(db):
        raise HTTPException(403, "Google sign-in is not configured.")
    if not secret:
        raise HTTPException(401, "Refresh this page and try Google sign-in again.")
    try:
        claims = id_token.verify_oauth2_token(payload.credential.get_secret_value(), GoogleRequest(), client)
    except (ValueError, GoogleAuthError):
        raise HTTPException(401, "Could not verify Google sign-in. Please retry.")
    if claims.get("nonce") != digest(secret):
        raise HTTPException(401, "Refresh this page and try Google sign-in again.")
    email = str(claims.get("email", "")).lower()
    subject = claims.get("sub")
    if (not subject or claims.get("email_verified") is not True or
            str(claims.get("hd", "")).lower() not in domains or
            email.count("@") != 1 or email.split("@")[1] not in domains):
        raise HTTPException(403, "Choose your college Google Workspace account.")
    db.execute(text("LOCK TABLE credentials IN SHARE ROW EXCLUSIVE MODE"))
    row = db.execute(text("""SELECT c.*,m.active FROM credentials c JOIN members m ON c.member=m.id
        WHERE c.google_sub=:sub OR c.email=:email ORDER BY (c.google_sub=:sub) DESC NULLS LAST
        LIMIT 1 FOR UPDATE"""), dict(sub=subject,email=email)).first()
    if row:
        if not row.active or row.google_sub not in (None, subject):
            raise HTTPException(403, "Contact your administrator for access.")
        if payload.code or payload.setup:
            raise HTTPException(409, "Account already registered. Return to sign in.")
        if not row.google_sub:
            if not payload.password:
                raise HTTPException(409, "Enter your existing tracker password, then choose Google again to link your account.")
            if throttled(db, request, email):
                return JSONResponse({"detail":"Too many attempts. Try again in ten minutes."}, 429)
            if not verify(payload.password.get_secret_value(), row.password_hash):
                return JSONResponse({"detail":"Incorrect tracker password."}, 401)
            db.execute(text("UPDATE credentials SET google_sub=:sub WHERE member=:id"),
                       dict(sub=subject, id=row.member))
            audit(db, row.member, "Linked college Google account")
        result = issue(db, request, response, row.member)
    elif payload.code or payload.setup:
        result = register(db, request, response, email, str(claims.get("name") or email)[:80],
                          payload.code, subject=subject)
    else:
        raise HTTPException(403, "Ask your administrator for an invitation code.")
    response.delete_cookie("eidc_google", path="/api/auth")
    return result
