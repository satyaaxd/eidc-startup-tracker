from datetime import datetime, timezone

from sqlalchemy.orm import Session
from . import models, schemas


def create_discovery_job(db: Session):
    db_job = models.DiscoveryJob(status="running")
    db.add(db_job)
    db.commit()
    db.refresh(db_job)
    return db_job


def update_discovery_job(db: Session, job_id: int, status: str, records_found: int):
    db_job = db.query(models.DiscoveryJob).filter(models.DiscoveryJob.id == job_id).first()
    if db_job:
        db_job.status = status
        db_job.records_found = records_found
        db_job.completed_at = datetime.now(timezone.utc)
        db.commit()
        db.refresh(db_job)
    return db_job


def get_latest_job(db: Session):
    return db.query(models.DiscoveryJob).order_by(models.DiscoveryJob.id.desc()).first()


def create_lead(db: Session, lead: schemas.StartupLeadCreate):
    # Check if duplicate exists
    existing = (
        db.query(models.StartupLead)
        .filter(models.StartupLead.deduplication_key == lead.deduplication_key)
        .first()
    )
    if existing:
        return existing

    db_lead = models.StartupLead(
        deduplication_key=lead.deduplication_key,
        institution_name=lead.institution_name,
        startup_name=lead.startup_name,
        summary=lead.summary,
        stage=lead.stage,
        domains=lead.domains,
        support_needed=lead.support_needed,
        affiliation_status=lead.affiliation_status,
        evidence=lead.evidence,
    )
    db.add(db_lead)
    db.commit()
    db.refresh(db_lead)

    for sp in lead.source_posts:
        db_post = models.SourcePost(
            lead_id=db_lead.id,
            source_platform=sp.source_platform,
            original_post_url=sp.original_post_url,
            post_text=sp.post_text,
            posted_at=sp.posted_at,
        )
        db.add(db_post)
    db.commit()

    return db_lead


def get_leads(db: Session, skip: int = 0, limit: int = 100, affiliation: str = None):
    query = db.query(models.StartupLead)
    if affiliation and affiliation != "all":
        query = query.filter(models.StartupLead.affiliation_status == affiliation)
    return query.order_by(models.StartupLead.discovery_timestamp.desc()).offset(skip).limit(limit).all()
