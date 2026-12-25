import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI, Depends, BackgroundTasks, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy.orm import Session
from typing import List

from . import models, schemas, crud, database
from .database import get_db
from .discovery import pipeline

logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Create tables on startup only when the DB is reachable."""
    try:
        models.Base.metadata.create_all(bind=database.engine)
        logger.info("Database tables created successfully.")
    except Exception as e:
        logger.warning("Could not create tables at startup (DB may be offline): %s", e)
    yield


app = FastAPI(title="College Startup Scout API", lifespan=lifespan)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # In production, restrict this
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.get("/api/health")
def health_check():
    return {"status": "ok", "service": "Startup Scout Discovery API"}


def _run_discovery_in_background(job_id: int):
    """
    Background task that opens its own DB session.

    FastAPI's request-scoped session is closed before a BackgroundTask
    runs, so the task must manage its own session lifecycle.
    """
    db = database.SessionLocal()
    try:
        leads = pipeline.run_discovery_pipeline()
        records_added = 0
        for lead_create in leads:
            existing = (
                db.query(models.StartupLead)
                .filter(models.StartupLead.deduplication_key == lead_create.deduplication_key)
                .first()
            )
            if not existing:
                crud.create_lead(db, lead_create)
                records_added += 1
        crud.update_discovery_job(db, job_id, "completed", records_added)
    except Exception as e:
        logger.exception("Discovery job %s failed", job_id)
        try:
            crud.update_discovery_job(db, job_id, f"failed: {str(e)}", 0)
        except Exception:
            logger.exception("Could not mark job %s as failed", job_id)
    finally:
        db.close()


@app.post("/api/discovery/gather", response_model=schemas.DiscoveryJobResponse)
def trigger_discovery(background_tasks: BackgroundTasks, db: Session = Depends(get_db)):
    job = crud.create_discovery_job(db)
    background_tasks.add_task(_run_discovery_in_background, job.id)
    return job


@app.get("/api/discovery/status", response_model=schemas.DiscoveryJobResponse)
def get_discovery_status(db: Session = Depends(get_db)):
    job = crud.get_latest_job(db)
    if not job:
        raise HTTPException(status_code=404, detail="No jobs found")
    return job


@app.get("/api/leads", response_model=List[schemas.StartupLeadResponse])
def get_leads(skip: int = 0, limit: int = 100, affiliation: str = None, db: Session = Depends(get_db)):
    return crud.get_leads(db, skip=skip, limit=limit, affiliation=affiliation)
