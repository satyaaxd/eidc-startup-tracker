import base64
import subprocess
import sys
from pathlib import Path

from fastapi import HTTPException, Request
from sqlalchemy import text

MAX_BYTES = 10 * 1024 * 1024


async def read_pdf(request: Request):
    if request.headers.get("content-type", "").split(";")[0].lower() != "application/pdf":
        raise HTTPException(415, "Choose a PDF file.")
    body = bytearray()
    async for chunk in request.stream():
        if len(body) + len(chunk) > MAX_BYTES:
            raise HTTPException(413, "Choose a PDF up to 10 MB.")
        body.extend(chunk)
    if not body.startswith(b"%PDF-"):
        raise HTTPException(422, "Choose a valid PDF.")
    return bytes(body)


def save_deck(db, startup_id, actor_id, version, document):
    try:
        slides = subprocess.run(
            [sys.executable, "-I", str(Path(__file__).with_name("render_deck.py"))],
            input=document, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            timeout=20, check=True,
        ).stdout.decode("ascii")
    except (subprocess.CalledProcessError, subprocess.TimeoutExpired):
        raise HTTPException(422, "Could not preview this file. Try a compressed, unlocked PDF with up to 50 pages.")

    values = dict(id=startup_id, actor=actor_id, version=version, pdf=document, slides=slides)
    if version == 0:
        sql = """INSERT INTO startup_pitch_decks(startup_id, uploaded_by, document, slides)
                 VALUES (:id, :actor, :pdf, CAST(:slides AS jsonb))
                 ON CONFLICT DO NOTHING RETURNING version"""
    else:
        sql = """UPDATE startup_pitch_decks SET document=:pdf, slides=CAST(:slides AS jsonb),
                 uploaded_by=:actor, uploaded_at=now(), version=version+1
                 WHERE startup_id=:id AND version=:version RETURNING version"""
    saved = db.scalar(text(sql), values)
    if saved is None:
        raise HTTPException(409, "The pitch deck changed. Refresh the startup and try again.")
    return {"version": saved}


def load_deck(db, startup_id):
    row = db.execute(text("""SELECT document, slides, version, uploaded_at
        FROM startup_pitch_decks WHERE startup_id=:id"""), dict(id=startup_id)).first()
    if not row:
        return {"version": 0}
    return dict(version=row.version, uploaded_at=row.uploaded_at, pages=row.slides,
                pdf=base64.b64encode(row.document).decode("ascii"))
