from pydantic import BaseModel, ConfigDict
from typing import Optional, List
from datetime import datetime


class SourcePostBase(BaseModel):
    source_platform: str
    original_post_url: Optional[str] = None
    post_text: Optional[str] = None
    posted_at: Optional[datetime] = None


class SourcePostResponse(SourcePostBase):
    id: int
    lead_id: int

    model_config = ConfigDict(from_attributes=True)


class StartupLeadBase(BaseModel):
    institution_name: str
    startup_name: Optional[str] = None
    summary: str
    stage: str
    domains: str
    support_needed: str
    affiliation_status: str
    evidence: str


class StartupLeadCreate(StartupLeadBase):
    deduplication_key: str
    source_posts: List[SourcePostBase]


class StartupLeadResponse(StartupLeadBase):
    id: int
    deduplication_key: str
    discovery_timestamp: datetime
    incubation_status: str

    model_config = ConfigDict(from_attributes=True)


class DiscoveryJobResponse(BaseModel):
    id: int
    status: str
    started_at: datetime
    completed_at: Optional[datetime] = None
    records_found: int

    model_config = ConfigDict(from_attributes=True)
