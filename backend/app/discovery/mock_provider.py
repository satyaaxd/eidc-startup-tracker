from .provider_interface import DiscoveryProviderInterface
from typing import List, Dict, Any
import time

class MockDiscoveryProvider(DiscoveryProviderInterface):
    def search(self, query: str, limit: int = 10) -> List[Dict[str, Any]]:
        # Simulate network latency
        time.sleep(1)
        
        # Synthetic mock data
        return [
            {
                "platform": "mock_linkedin",
                "post_url": "https://linkedin.com/mock/123",
                "text": "Excited to launch our MVP at Rajalakshmi Engineering College! We are building a new AI tool for students. #startup #REC",
                "author": "Mock Student A",
                "posted_at": "2023-10-01T12:00:00Z"
            },
            {
                "platform": "mock_twitter",
                "post_url": "https://twitter.com/mock/456",
                "text": "Just had a great idea for a sustainability startup. Looking for co-founders from Rajalakshmi Engineering College.",
                "author": "Mock Student B",
                "posted_at": "2023-10-02T15:30:00Z"
            }
        ][:limit]
