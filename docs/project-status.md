# Project Status

## Current Phase

Phase 0: Project environment and repository baseline.

## Confirmed Conditions

- Project: Project 1, Aviation Component Lifecycle and Maintenance Management System.
- Team size: 2 people.
- The other team member uses Claude Code.
- Backend framework: FastAPI.
- Frontend framework: Vue.
- Database: MySQL 8.0.45.
- Database host: `127.0.0.1`.
- Database port: `3306`.
- Official database: `aviation_maintenance`.
- Performance test database: `aviation_maintenance_perf`.
- 10k, 100k, and 1m scale performance experiments are confirmed teacher requirements.
- NACA data is course-provided engineering support data.

## Phase 0 Scope

Allowed:

- Check repository structure.
- Check Git state.
- Create project instructions.
- Create ignore rules.
- Create `.env.example` with placeholders.
- Check Python, FastAPI, Uvicorn, and MySQL client availability.
- Create documentation directory and baseline documentation templates.

Not allowed in Phase 0:

- Business table creation.
- Trigger or stored procedure creation.
- Database modification.
- Business API development.
- Vue page development.
- NACA data import.
- Performance data generation.

## Current Repository Observations

- `backend/main.py` exists and is currently empty.
- `frontend/` exists and is currently empty.
- `.venv/` exists and contains FastAPI and Uvicorn.
- Git has not been initialized in the workspace yet.

## Pending Manual Checks

Run the following MySQL checks locally without committing credentials:

```sql
SELECT VERSION();
SHOW DATABASES LIKE 'aviation_maintenance';
SHOW DATABASES LIKE 'aviation_maintenance_perf';
```

## Next Phase

Phase 1: Requirements, business assumptions, and component state machine.

Planned outputs:

- `docs/requirements-traceability.md`
- `docs/business-assumptions.md`
- `docs/component-state-machine.md`

Phase 1 must not write SQL until the business assumptions and state transitions are reviewed.
