import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.database import Base, get_db
from app.main import app

# Use SQLite for testing — no PostgreSQL dependency
SQLALCHEMY_DATABASE_URL = "sqlite:///./test.db"

engine = create_engine(
    SQLALCHEMY_DATABASE_URL, connect_args={"check_same_thread": False}
)
TestingSessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)

# Create all tables in the test database
Base.metadata.create_all(bind=engine)


def override_get_db():
    db = TestingSessionLocal()
    try:
        yield db
    finally:
        db.close()


# Override the canonical get_db that main.py imports from database.py
app.dependency_overrides[get_db] = override_get_db

client = TestClient(app)


def test_health_check():
    response = client.get("/api/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok", "service": "Startup Scout Discovery API"}


def test_gather_and_status():
    response = client.post("/api/discovery/gather")
    assert response.status_code == 200
    data = response.json()
    assert data["status"] == "running"

    status_response = client.get("/api/discovery/status")
    assert status_response.status_code == 200


def test_get_leads():
    response = client.get("/api/leads")
    assert response.status_code == 200
    assert isinstance(response.json(), list)
