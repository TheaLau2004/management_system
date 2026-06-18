# AI Usage Audit Log

This file records AI-assisted work from the beginning of the project. Do not include real secrets, private database passwords, or sensitive personal information.

## Audit Template

| Date | Tool | Prompt Summary | AI Output Summary | Human Review Method | Issues Found | Fix Applied | Verification Result | Related File/Commit |
|---|---|---|---|---|---|---|---|---|
| 2026-06-12 | Codex | Phase 0 repository baseline setup | Created baseline instructions, ignore rules, environment example, and documentation templates | Checked against project PDF, teacher supplement, and user phase constraints | None in generated files; real password intentionally excluded | Used placeholders only | Pending user acceptance | `AGENTS.md`, `.gitignore`, `.env.example`, `docs/project-status.md` |

## Known Audit Topics To Track Later

- Distinguish current active installation uniqueness from historical interval overlap.
- Avoid switching from FastAPI to Flask without explicit approval.
- Avoid duplicate sources of truth between status fields and lifecycle records.
- Record the project-scope correction that removed the wrongly added separate data module from Project 1.
- Record the performance experiment correction: the 10k/100k/1m requirement is now confirmed by teacher supplement material.
