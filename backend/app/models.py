from sqlalchemy import Column, Integer, String, DateTime, Text, ForeignKey
from sqlalchemy.sql import func
from .database import Base

class DiscoveryJob(Base):
    __tablename__ = "discovery_jobs"
    
    id = Column(Integer, primary_key=True, index=True)
    status = Column(String, default="running")
    started_at = Column(DateTime(timezone=True), server_default=func.now())
    completed_at = Column(DateTime(timezone=True), nullable=True)
    records_found = Column(Integer, default=0)

class StartupLead(Base):
    __tablename__ = "startup_leads"
    
    id = Column(Integer, primary_key=True, index=True)
    deduplication_key = Column(String, unique=True, index=True)
    institution_name = Column(String)
    startup_name = Column(String, nullable=True)
    summary = Column(Text)
    stage = Column(String) # idea, prototype, MVP, launched, unknown
    domains = Column(String) # comma-separated
    support_needed = Column(String)
    affiliation_status = Column(String) # verified, probable, unverified
    evidence = Column(Text)
    discovery_timestamp = Column(DateTime(timezone=True), server_default=func.now())
    incubation_status = Column(String, default="pending") # pending, reviewed, contacted, shortlisted

class SourcePost(Base):
    __tablename__ = "source_posts"
    
    id = Column(Integer, primary_key=True, index=True)
    lead_id = Column(Integer, ForeignKey("startup_leads.id"))
    source_platform = Column(String)
    original_post_url = Column(String, nullable=True)
    post_text = Column(Text, nullable=True)
    posted_at = Column(DateTime(timezone=True), nullable=True)
