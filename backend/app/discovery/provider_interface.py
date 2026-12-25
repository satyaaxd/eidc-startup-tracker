from abc import ABC, abstractmethod
from typing import List, Dict, Any

class DiscoveryProviderInterface(ABC):
    @abstractmethod
    def search(self, query: str, limit: int = 10) -> List[Dict[str, Any]]:
        """
        Executes a search using the given provider.
        Should return a list of dictionaries representing the raw results.
        """
        pass
