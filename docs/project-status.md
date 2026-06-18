# Project Status

## Current Phase

Phase 5 completed: transaction design and verification passed in the isolated test database. Phase 6 has not started.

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
- Project 1 scope excludes the separate course data module; that data belongs to a separate project.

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
- External data import outside Project 1 scope.
- Performance data generation.

## Current Repository Observations

- Phase 3 core schema, Phase 4 database rules, and Phase 5 transaction verification have been completed in project files.
- Frontend and backend directories exist for later application integration.
- Git has been initialized.

## Pending Manual Checks

Run the following MySQL checks locally without committing credentials:

```sql
SELECT VERSION();
SHOW DATABASES LIKE 'aviation_maintenance';
SHOW DATABASES LIKE 'aviation_maintenance_perf';
```

## Next Phase

Phase 6: Complex business queries.

Planned outputs:

- lifecycle timeline query
- current aircraft assembly query
- component installation and flight usage statistics
- maintenance, replacement, retirement, and operator workload statistics

Phase 6 must include only lifecycle and maintenance queries from Project 1.
