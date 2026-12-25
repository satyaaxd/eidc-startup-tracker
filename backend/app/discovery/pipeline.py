import hashlib
from datetime import datetime, timezone
from typing import List, Dict, Any
from .mock_provider import MockDiscoveryProvider
from .. import schemas

# In a real app, this would use an LLM or NLP to extract structured data
def process_raw_post(raw_post: Dict[str, Any]) -> schemas.StartupLeadCreate:
    text = raw_post.get("text", "")
    
    # Simple mock processing logic
    stage = "unknown"
    if "MVP" in text:
        stage = "MVP"
    elif "idea" in text:
        stage = "idea"
        
    affiliation = "unverified"
    if "Rajalakshmi Engineering College" in text or "REC" in text:
        affiliation = "verified" # mock simplification
        
    summary = f"Student discussing {stage} related to AI/Sustainability"
    
    # Generate stable deduplication key
    post_url = raw_post.get("post_url", str(datetime.now().timestamp()))
    dedup_key = hashlib.md5(post_url.encode()).hexdigest()
    
    source_post = schemas.SourcePostBase(
        source_platform=raw_post.get("platform", "unknown"),
        original_post_url=raw_post.get("post_url"),
        post_text=text,
        posted_at=datetime.now(timezone.utc)
    )
    
    return schemas.StartupLeadCreate(
        institution_name="Rajalakshmi Engineering College",
        startup_name="Mock Startup Name", # Would be extracted by LLM
        summary=summary,
        stage=stage,
        domains="AI, Education", # Mocked
        support_needed="Co-founders", # Mocked
        affiliation_status=affiliation,
        evidence=f"Mentioned in {raw_post.get('platform')} post",
        deduplication_key=dedup_key,
        source_posts=[source_post]
    )

def run_discovery_pipeline() -> List[schemas.StartupLeadCreate]:
    provider = MockDiscoveryProvider()
    
    queries = [
        '"Rajalakshmi Engineering College" startup',
        '"Rajalakshmi Engineering College" founder'
    ]
    
    all_leads = []
    
    for query in queries:
        raw_results = provider.search(query, limit=2)
        for raw in raw_results:
            lead = process_raw_post(raw)
            if lead.affiliation_status == "verified" or lead.affiliation_status == "probable":
                all_leads.append(lead)
                
    return all_leads
