# EIDC Startup Tracker

The tracker helps the EIDC team manage startup profiles, pitch decks, incubation tasks and reports. It uses Flutter Web, FastAPI and PostgreSQL.

Start with the [tracker setup guide](flutter_app/README.md) for database setup, first administrator registration and local development. The [delivery plan](EIDC_PLAN.md) describes the workflows and release checklist.

- `flutter_app/` contains the Flutter interface and widget tests.
- `backend/tracker/` contains the tracker API, PostgreSQL migrations and optional fictional sample data.
- `backend/tests/` contains API and task indicator tests.

The repository excludes local credentials, database contents, uploaded documents and generated builds. The legacy Scout prototype below has its own frontend, API and database.

## Release status

The local preview includes profiles, linked tasks, pitch decks, team access and operational reports. Production rollout still needs verified account recovery and an institutional data migration. Start with fictional records while setting up the local app.

---

# Legacy Scout discovery tool

A personal startup discovery tool to identify potential student founders and early-stage ventures associated with Rajalakshmi Engineering College.

## Features
- **Frontend**: React + TypeScript + Vite. Minimal and clean UI with a "Gather" button to trigger the discovery pipeline.
- **Backend**: Python + FastAPI. Exposes REST API for discovery jobs and leads retrieval.
- **Database**: PostgreSQL with SQLAlchemy.
- **Discovery Provider**: A mock provider interface that can be replaced with a real LinkedIn/public web search API in the future.

## Prerequisites
- Node.js (v18+)
- Python (3.9+)
- Docker & Docker Compose (for PostgreSQL)

## Setup Instructions

### 1. Database Setup
```bash
docker-compose up -d
```

### 2. Backend Setup
```bash
cd backend
python -m venv venv
source venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
```

### 3. Frontend Setup
```bash
cd frontend
npm install
```

## Running the Application

1. **Start the Backend**
```bash
cd backend
source venv/bin/activate
uvicorn app.main:app --reload --port 8000
```

2. **Start the Frontend**
```bash
cd frontend
npm run dev
```

## Running Tests
```bash
cd backend
pytest
```

## Current Status & Next Steps
- **What works:** The full stack including frontend React app, FastAPI backend, PostgreSQL database models, Mock discovery provider generating synthetic test data, background tasks for discovery runs, and data deduplication.
- **What requires integration:** A real, authorized discovery provider (e.g. specialized API) must be implemented in `backend/app/discovery/pipeline.py` to replace the `MockDiscoveryProvider`. Due to LinkedIn scraping constraints, this requires an authorized API.
