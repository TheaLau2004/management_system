# Project Instructions

## Safety Rules

- Do not batch-delete files or directories.
- Do not use destructive recursive deletion commands, including:
  - `del /s`
  - `rd /s`
  - `rmdir /s`
  - `Remove-Item -Recurse`
  - `rm -rf`
- If a file must be deleted, delete only one explicit file path at a time, for example:
  - `Remove-Item "C:\path\to\file.txt"`
- If bulk deletion seems necessary, stop and ask the user to delete files manually.

## Credential Rules

- Do not hard-code real database passwords in source code, documentation, scripts, or commit-ready files.
- Store local database credentials only in `.env`.
- Keep `.env` out of version control.
- Commit only `.env.example` with placeholder values.
- If a tracked or commit-ready file contains a real password, report the file path without repeating the password.

## Current Project Baseline

- Project: Project 1, Aviation Component Lifecycle and Maintenance Management System.
- Database: MySQL 8.0.45.
- Backend: FastAPI.
- Frontend: Vue.
- Official database name: `aviation_maintenance`.
- Performance test database name: `aviation_maintenance_perf`.
- Project 1 does not include the separate course data module; keep the scope focused on aviation component lifecycle and maintenance management.

## Phase Discipline

- Work in explicit phases.
- Phase 0 is environment and repository baseline only.
- Do not create business tables, triggers, stored procedures, APIs, Vue pages, external data imports, or performance data during Phase 0.
