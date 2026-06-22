"""
Enrich the demo database with visually-appealing data for Analytics charts.

Usage:
    cd backend
    python scripts/enrich_demo.py              # insert enrichment data
    python scripts/enrich_demo.py --reset      # delete enrichment data first, then re-insert

Design goals (4 charts on Analytics page):
    Chart 1 — Model Maintenance Quality: 8 models, varied repaired/rework/irreparable profiles
    Chart 2 — Maintenance Intervals:     visible min/avg/max spread per model
    Chart 3 — Retirement Reasons:        5 distinct reasons, donut-friendly distribution
    Chart 4 — Operator Responsibility:   8 operators, distinct stacked profiles

All enrichment rows use a known ID prefix/pattern so --reset can clean them up safely.

The script reads the same .env files as the FastAPI backend (project-root/.env then backend/.env).
"""

from __future__ import annotations

import argparse
import os
import sys
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any

import pymysql

# ---------------------------------------------------------------------------
# env loading (same logic as backend/app/core/config.py)
# ---------------------------------------------------------------------------

PROJECT_ROOT = Path(__file__).resolve().parents[2]
BACKEND_ROOT = PROJECT_ROOT / "backend"


def _read_env_file(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    if not path.exists():
        return values
    for raw_line in path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        values[key.strip()] = value.strip().strip('"').strip("'")
    return values


def _merged_env() -> dict[str, str]:
    merged = _read_env_file(PROJECT_ROOT / ".env")
    merged.update(_read_env_file(BACKEND_ROOT / ".env"))
    merged.update(os.environ)
    return merged


# ---------------------------------------------------------------------------
# sentinel check (idempotency guard)
# ---------------------------------------------------------------------------

ENRICH_SENTINEL = "ENRICH-DEMO-SENTINEL"


def enrichment_exists(cursor) -> bool:
    cursor.execute(
        "SELECT COUNT(*) FROM component_model WHERE model_code = %s",
        (ENRICH_SENTINEL,),
    )
    return cursor.fetchone()[0] > 0


def delete_enrichment(cursor):
    """Remove all enrichment rows by known prefixes/IDs."""
    tables = [
        ("retirement_record", "retirement_id BETWEEN 10001 AND 10099"),
        ("flight_log", "flight_id BETWEEN 9001 AND 9099"),
        ("maintenance_release_record", "release_id BETWEEN 8001 AND 8099"),
        ("maintenance_record", "maintenance_id BETWEEN 7001 AND 7199"),
        ("installation_record", "installation_id BETWEEN 6001 AND 6099"),
        ("component", "component_id BETWEEN 2001 AND 2099"),
        ("operator_user", "operator_id BETWEEN 201 AND 299"),
        ("component_model", "model_id BETWEEN 201 AND 299"),
    ]
    for table, where in tables:
        cursor.execute(f"DELETE FROM {table} WHERE {where}")
        print(f"  CLEARED {cursor.rowcount} rows from {table}")


# ---------------------------------------------------------------------------
# data insertion
# ---------------------------------------------------------------------------


def enrich(cursor):
    """Insert all enrichment data. Must be called within a transaction."""
    print("Inserting enrichment models...")
    _insert_models(cursor)
    print("Inserting enrichment operators...")
    _insert_operators(cursor)
    print("Inserting enrichment components...")
    _insert_components(cursor)
    print("Inserting enrichment aircraft...")
    _insert_aircraft(cursor)
    print("Inserting enrichment installations...")
    _insert_installations(cursor)
    print("Inserting enrichment maintenance records...")
    _insert_maintenance(cursor)
    print("Inserting enrichment maintenance releases...")
    _insert_releases(cursor)
    print("Inserting enrichment flights...")
    _insert_flights(cursor)
    print("Inserting enrichment retirements...")
    _insert_retirements(cursor)


# ===================================================================
# Model profiles — 8 total (4 existing + 4 enrichment)
# ===================================================================

EXISTING_MODELS = {
    "MD-AERO-CTRL": 101,
    "MD-MECH-GEAR": 102,
    "MD-HYD-PUMP": 103,
    "MD-AVN-SENSOR": 104,
}

NEW_MODELS = [
    # (model_id, model_code, model_name, category, design_life_hours, maintenance_interval_hours)
    (201, "MD-FUEL-SYS", "Fuel System Pump", "hydraulic", 1800.0, 250.0),
    (202, "MD-ELEC-CTRL", "Electronic Control Unit", "avionics", None, 300.0),
    (203, "MD-STRUCT-ACT", "Structural Actuator Assembly", "mechanical", 2000.0, 350.0),
    (204, "MD-NAV-MOD", "Navigation Module", "avionics", 1500.0, 200.0),
    # sentinel row for idempotency
    (299, ENRICH_SENTINEL, "Enrichment Sentinel", "mechanical", 1.0, 1.0),
]

ALL_MODELS = {
    **EXISTING_MODELS,
    **{m[1]: m[0] for m in NEW_MODELS if m[0] != 299},
}


def _insert_models(cursor):
    for mid, code, name, cat, design, interval in NEW_MODELS:
        cursor.execute(
            """INSERT INTO component_model (model_id, model_code, model_name, category,
               design_life_hours, maintenance_interval_hours, description)
               VALUES (%s,%s,%s,%s,%s,%s,%s)""",
            (mid, code, name, cat, design, interval, f"Enrichment demo model: {name}"),
        )


# ===================================================================
# Operators — 8 total (5 existing + 3 enrichment)
# ===================================================================

EXISTING_OPERATORS = {
    "OP-INS-001": 101,  # Installer Zhang
    "OP-RMV-001": 102,  # Remover Li
    "OP-MNT-001": 103,  # Technician Wang
    "OP-APR-001": 104,  # Approver Chen
    "OP-GEN-001": 105,  # Generalist Zhao
}

NEW_OPERATORS = [
    # (operator_id, operator_no, name, role)
    (201, "OP-INS-002", "Installer Liu", "installer"),
    (202, "OP-MNT-002", "Technician Sun", "technician"),
    (203, "OP-APR-002", "Inspector Wu", "approver"),
]


def _insert_operators(cursor):
    for oid, ono, name, role in NEW_OPERATORS:
        cursor.execute(
            """INSERT INTO operator_user (operator_id, operator_no, name, role, is_active, created_at)
               VALUES (%s,%s,%s,%s,TRUE,'2026-01-15 08:00:00')""",
            (oid, ono, name, role),
        )


# ===================================================================
# Components — ~40 new (total ~48 with existing 8)
# ===================================================================
# component_id range: 2001-2040
# Each model gets ~5 components

COMPONENT_SPECS = [
    # MD-AERO-CTRL (101) — extra 4 (existing has 2)
    *[(2001 + i, 101, f"CMP-AERO-{i+3:02d}", f"BATCH-AERO-{i+3:02d}") for i in range(4)],
    # MD-MECH-GEAR (102) — extra 4 (existing has 2)
    *[(2005 + i, 102, f"CMP-MECH-{i+3:02d}", f"BATCH-MECH-{i+3:02d}") for i in range(4)],
    # MD-HYD-PUMP (103) — extra 4 (existing has 2)
    *[(2009 + i, 103, f"CMP-HYD-{i+3:02d}", f"BATCH-HYD-{i+3:02d}") for i in range(4)],
    # MD-AVN-SENSOR (104) — extra 4 (existing has 2)
    *[(2013 + i, 104, f"CMP-AVN-{i+3:02d}", f"BATCH-AVN-{i+3:02d}") for i in range(4)],
    # MD-FUEL-SYS (201) — 5 new
    *[(2017 + i, 201, f"CMP-FUEL-{i+1:02d}", f"BATCH-FUEL-{i+1:02d}") for i in range(5)],
    # MD-ELEC-CTRL (202) — 5 new
    *[(2022 + i, 202, f"CMP-ELEC-{i+1:02d}", f"BATCH-ELEC-{i+1:02d}") for i in range(5)],
    # MD-STRUCT-ACT (203) — 5 new
    *[(2027 + i, 203, f"CMP-STRUCT-{i+1:02d}", f"BATCH-STRUCT-{i+1:02d}") for i in range(5)],
    # MD-NAV-MOD (204) — 5 new
    *[(2032 + i, 204, f"CMP-NAV-{i+1:02d}", f"BATCH-NAV-{i+1:02d}") for i in range(5)],
]


def _insert_components(cursor):
    status_cycle = ["available", "installed", "maintenance_pending", "under_maintenance", "retired"]
    for idx, (cid, mid, cno, batch) in enumerate(COMPONENT_SPECS):
        status = status_cycle[idx % 5]
        mfg = datetime(2025, 11, 1) + timedelta(days=idx * 3)
        inbound = mfg + timedelta(days=30)
        cursor.execute(
            """INSERT INTO component (component_id, component_no, model_id, batch_no,
               manufacture_date, inbound_at, current_status, created_at)
               VALUES (%s,%s,%s,%s,%s,%s,%s,%s)""",
            (cid, cno, mid, batch, mfg.strftime("%Y-%m-%d"), inbound.strftime("%Y-%m-%d %H:%M:%S"), status, inbound.strftime("%Y-%m-%d %H:%M:%S")),
        )


# ===================================================================
# Aircraft — keep existing 3 (AC-001..AC-003), no enrichment needed
# ===================================================================

EXISTING_AIRCRAFT = {
    "AC-001": 101,
    "AC-002": 102,
    "AC-003": 103,
}


def _insert_aircraft(_cursor):
    pass  # existing aircraft are sufficient


# ===================================================================
# Installations — ~55 total (existing 5 + ~50 enrichment)
# ===================================================================
# installation_id range: 6001-6055
# Each installed component gets at least one installation
# Some components get 2+ installations (to generate replacement stats)

# Format: (installation_id, component_id, aircraft_id, position_code,
#          installed_at_days_offset, removed_at_days_offset_or_None,
#          install_reason, remove_reason, installed_by, removed_by)
# Base date for all offsets: 2026-01-05

BASE_DATE = datetime(2026, 1, 5)


def _insert_installations(cursor):
    installs = []

    # ---- MD-AERO-CTRL existing components ----
    # CMP-AV-001 (1001): already has a release record, keep available
    # CMP-AV-002 (1007): already installed on AC-003 WING-LEFT

    # ---- MD-AERO-CTRL enrichment components (2001-2004) ----
    installs += [
        (6001, 2001, 101, "WING-RIGHT", 60, None, "Initial wing surface installation", None, 101, None),
        (6002, 2002, 102, "TAIL-CTRL", 65, 180, "Tail control test install", "Scheduled removal after test", 101, 102),
        (6003, 2002, 103, "TAIL-CTRL", 200, None, "Re-install on AC-003", None, 201, None),
        (6004, 2003, 101, "FLAP-A", 70, 150, "Flap section trial", "Wear inspection", 201, 102),
        (6005, 2004, 102, "FLAP-B", 80, None, "Replacement flap section", None, 101, None),
    ]

    # ---- MD-MECH-GEAR enrichment components (2005-2008) ----
    installs += [
        (6006, 2005, 101, "GEAR-RIGHT", 50, None, "Right landing gear install", None, 101, None),
        (6007, 2006, 102, "GEAR-LEFT", 55, 200, "Left gear trial", "Routine swap", 101, 102),
        (6008, 2006, 103, "GEAR-LEFT", 220, None, "Re-install on AC-003", None, 201, None),
        (6009, 2007, 101, "GEAR-NOSE", 90, 300, "Nose gear test", "Inspection cycle", 201, 102),
        (6010, 2007, 102, "GEAR-NOSE", 320, 400, "Re-install", "Scheduled removal", 101, 102),
        (6011, 2007, 103, "GEAR-NOSE", 420, None, "Final install on AC-003", None, 201, None),
        (6012, 2008, 101, "ACTUATOR-MAIN", 100, None, "Actuator assembly", None, 101, None),
    ]

    # ---- MD-HYD-PUMP enrichment components (2009-2012) ----
    installs += [
        (6013, 2009, 102, "HYD-BAY-1", 45, 160, "Hydraulic pump install", "Pressure test complete", 201, 102),
        (6014, 2010, 103, "HYD-BAY-2", 75, None, "Hydraulic system trial", None, 101, None),
        (6015, 2011, 101, "HYD-BAY-1", 95, 250, "Pump replacement", "Leak found", 201, 102),
        (6016, 2012, 102, "HYD-BAY-2", 110, None, "New pump install", None, 101, None),
    ]

    # ---- MD-AVN-SENSOR enrichment components (2013-2016) ----
    installs += [
        (6017, 2013, 103, "AVN-BAY-1", 55, 170, "Sensor module install", "Calibration drift", 201, 102),
        (6018, 2013, 101, "AVN-BAY-1", 190, None, "Re-install calibrated sensor", None, 101, None),
        (6019, 2014, 102, "AVN-BAY-2", 85, 220, "Avionics test", "Signal issue", 101, 102),
        (6020, 2014, 103, "AVN-BAY-2", 240, None, "Re-install", None, 201, None),
        (6021, 2015, 101, "AVN-BAY-3", 105, None, "Sensor array", None, 101, None),
        (6022, 2016, 102, "AVN-BAY-3", 120, None, "Sensor replacement", None, 201, None),
    ]

    # ---- MD-FUEL-SYS (201) enrichment components (2017-2021) ----
    installs += [
        (6023, 2017, 101, "FUEL-PUMP-A", 40, 140, "Fuel pump install", "Routine check", 101, 102),
        (6024, 2017, 103, "FUEL-PUMP-A", 160, None, "Re-install", None, 201, None),
        (6025, 2018, 102, "FUEL-PUMP-B", 60, None, "Fuel system trial", None, 101, None),
        (6026, 2019, 101, "FUEL-VALVE", 80, 200, "Fuel valve install", "Inspection", 201, 102),
        (6027, 2020, 103, "FUEL-PUMP-A", 100, None, "Pump replacement", None, 101, None),
        (6028, 2021, 102, "FUEL-VALVE", 130, None, "Valve assembly", None, 201, None),
    ]

    # ---- MD-ELEC-CTRL (202) enrichment components (2022-2026) ----
    installs += [
        (6029, 2022, 101, "ELEC-BAY-1", 50, 180, "ECU install", "Firmware update", 101, 102),
        (6030, 2022, 103, "ELEC-BAY-1", 200, None, "Re-install updated ECU", None, 201, None),
        (6031, 2023, 102, "ELEC-BAY-2", 70, None, "Control unit", None, 101, None),
        (6032, 2024, 103, "ELEC-BAY-3", 90, 250, "Processor module", "Overheating", 201, 102),
        (6033, 2025, 101, "ELEC-BAY-2", 110, None, "Replacement ECU", None, 101, None),
        (6034, 2026, 102, "ELEC-BAY-3", 140, None, "New processor module", None, 201, None),
    ]

    # ---- MD-STRUCT-ACT (203) enrichment components (2027-2031) ----
    installs += [
        (6035, 2027, 103, "STRUCT-WING", 45, 165, "Actuator wing mount", "Wear check", 201, 102),
        (6036, 2027, 101, "STRUCT-WING", 185, None, "Re-install", None, 101, None),
        (6037, 2028, 102, "STRUCT-FUSE", 65, None, "Fuselage actuator", None, 201, None),
        (6038, 2029, 101, "STRUCT-TAIL", 85, 230, "Tail actuator", "Fatigue inspection", 101, 102),
        (6039, 2030, 103, "STRUCT-WING", 100, None, "Wing structure", None, 201, None),
        (6040, 2031, 102, "STRUCT-TAIL", 125, None, "Tail assembly", None, 101, None),
    ]

    # ---- MD-NAV-MOD (204) enrichment components (2032-2036) ----
    installs += [
        (6041, 2032, 101, "NAV-BAY-1", 55, 175, "NAV module install", "Calibration", 201, 102),
        (6042, 2032, 103, "NAV-BAY-1", 195, None, "Re-install calibrated NAV", None, 101, None),
        (6043, 2033, 102, "NAV-BAY-2", 75, None, "Navigation system", None, 201, None),
        (6044, 2034, 103, "NAV-BAY-1", 90, 220, "GPS module", "Signal degradation", 101, 102),
        (6045, 2035, 101, "NAV-BAY-2", 115, None, "NAV replacement", None, 101, None),
        (6046, 2036, 102, "NAV-BAY-3", 135, None, "Inertial NAV unit", None, 201, None),
    ]

    # ---- Extra installations for high-replacement models (for replacement stats) ----
    # Position GEAR-LEFT on AC-001: multiple replacements
    installs += [
        (6047, 2008, 103, "ACTUATOR-BACKUP", 145, None, "Backup actuator", None, 101, None),
        (6048, 2005, 103, "GEAR-RIGHT", 150, 310, "Cross-install", "End of trial", 201, 102),
        # Generate some immediate replacements
        (6049, 2010, 102, "HYD-BAY-3", 260, 260, "Immediate replacement after removal", "Same-day swap", 101, 102),
        (6050, 2015, 103, "AVN-BAY-4", 280, None, "Sensor expansion", None, 201, None),
    ]

    for inst in installs:
        iid, cid, aid, pos, offset_start, offset_end, reason_inst, reason_rem, inst_by, rem_by = inst
        installed_at = (BASE_DATE + timedelta(days=offset_start)).strftime("%Y-%m-%d %H:%M:%S")
        removed_at = (BASE_DATE + timedelta(days=offset_end)).strftime("%Y-%m-%d %H:%M:%S") if offset_end else None
        cursor.execute(
            """INSERT INTO installation_record
               (installation_id, component_id, aircraft_id, position_code,
                installed_at, removed_at, install_reason, remove_reason, installed_by, removed_by)
               VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)""",
            (iid, cid, aid, pos, installed_at, removed_at, reason_inst, reason_rem, inst_by, rem_by),
        )


# ===================================================================
# Maintenance records — ~80 total (existing 7 + ~73 enrichment)
# ===================================================================
# maintenance_id range: 7001-7080
#
# Chart 1 design: each model gets a distinct profile
#   MD-AERO-CTRL:    reliable — high repaired, low rework, 0 irreparable
#   MD-MECH-GEAR:    moderate — moderate counts, some rework
#   MD-HYD-PUMP:     problematic — noticeable irreparable
#   MD-AVN-SENSOR:   rework-prone — high rework rate
#   MD-FUEL-SYS:     excellent — almost all repaired
#   MD-ELEC-CTRL:    mixed — some rework, 1 irreparable
#   MD-STRUCT-ACT:   average — balanced
#   MD-NAV-MOD:      below-average — rework + irreparable

MAINTENANCE_PLANS = [
    # (model_code, [(num, repaired, rework, irreparable, cancelled), ...])
    # Each tuple = one batch with those result counts
    ("MD-AERO-CTRL", [
        (5, 4, 1, 0, 0),   # batch 1: mostly repaired
        (7, 6, 0, 0, 1),   # batch 2: mostly repaired + 1 cancelled
    ]),
    ("MD-MECH-GEAR", [
        (4, 2, 1, 0, 1),
        (6, 4, 1, 1, 0),
    ]),
    ("MD-HYD-PUMP", [
        (3, 1, 1, 1, 0),
        (5, 2, 0, 1, 2),
    ]),
    ("MD-AVN-SENSOR", [
        (3, 1, 2, 0, 0),
        (4, 1, 2, 0, 1),
    ]),
    ("MD-FUEL-SYS", [
        (6, 6, 0, 0, 0),
    ]),
    ("MD-ELEC-CTRL", [
        (4, 3, 0, 1, 0),
        (5, 3, 1, 0, 1),
    ]),
    ("MD-STRUCT-ACT", [
        (5, 3, 0, 1, 1),
    ]),
    ("MD-NAV-MOD", [
        (4, 2, 2, 0, 0),
        (4, 2, 1, 1, 0),
    ]),
]

# Repair duration ranges per model (hours) — creates varied line in Chart 1
REPAIR_DURATION = {
    "MD-AERO-CTRL": (12, 30),
    "MD-MECH-GEAR": (18, 45),
    "MD-HYD-PUMP": (20, 55),
    "MD-AVN-SENSOR": (8, 25),
    "MD-FUEL-SYS": (6, 18),
    "MD-ELEC-CTRL": (15, 50),
    "MD-STRUCT-ACT": (14, 40),
    "MD-NAV-MOD": (10, 35),
}

# Maintenance interval target (hours) — used to space completed_at dates
INTERVAL_TARGET = {
    "MD-AERO-CTRL": 185,
    "MD-MECH-GEAR": 230,
    "MD-HYD-PUMP": 165,
    "MD-AVN-SENSOR": 280,
    "MD-FUEL-SYS": 195,
    "MD-ELEC-CTRL": 250,
    "MD-STRUCT-ACT": 210,
    "MD-NAV-MOD": 175,
}


def _insert_maintenance(cursor):
    mid = 7001
    base_created = datetime(2026, 2, 1)

    # Map model_code -> list of component_ids
    model_components: dict[str, list[int]] = {}
    for cid, model_id, _cno, _batch in COMPONENT_SPECS:
        # reverse lookup model_code from model_id
        model_code = None
        for mc, mi in ALL_MODELS.items():
            if mi == model_id:
                model_code = mc
                break
        if model_code:
            model_components.setdefault(model_code, []).append(cid)

    # Also add existing components to models
    existing_component_models = {
        1001: "MD-AERO-CTRL", 1002: "MD-MECH-GEAR", 1003: "MD-HYD-PUMP",
        1004: "MD-AVN-SENSOR", 1005: "MD-MECH-GEAR", 1006: "MD-HYD-PUMP",
        1007: "MD-AERO-CTRL", 1008: "MD-AVN-SENSOR",
    }
    for cid, mc in existing_component_models.items():
        model_components.setdefault(mc, []).append(cid)

    for model_code, batches in MAINTENANCE_PLANS:
        components = model_components.get(model_code, [])
        if not components:
            continue
        dur_range = REPAIR_DURATION.get(model_code, (10, 30))
        interval = INTERVAL_TARGET.get(model_code, 200)

        comp_idx = 0
        for batch_total, n_repaired, n_rework, n_irreparable, n_cancelled in batches:
            results = (
                ["repaired"] * n_repaired
                + ["needs_rework"] * n_rework
                + ["irreparable"] * n_irreparable
                + ["cancelled"] * n_cancelled
            )
            # Distribute across components
            for i, result in enumerate(results):
                cid = components[comp_idx % len(components)]
                comp_idx += 1

                created_at = base_created + timedelta(days=mid * 3 % 180, hours=mid * 7 % 24)
                if result == "cancelled":
                    status = "cancelled"
                    started_at = None
                    completed_at = None
                    cancel_reason = "Fault not reproduced during pre-inspection" if mid % 2 == 0 else "Already repaired under different work order"
                else:
                    status = "completed"
                    started_at = created_at + timedelta(hours=4 + mid % 12)
                    dur = dur_range[0] + (mid * 17 % (dur_range[1] - dur_range[0]))
                    completed_at = started_at + timedelta(hours=dur)
                    cancel_reason = None

                # Interval spacing: components with multiple maintenance need
                # completed_at spaced by ~INTERVAL hours apart
                maintenance_types = ["corrective", "scheduled", "inspection", "rework"]
                mtype = maintenance_types[mid % len(maintenance_types)]

                cursor.execute(
                    """INSERT INTO maintenance_record
                       (maintenance_id, component_id, maintenance_type, fault_description,
                        status, result, created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by)
                       VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)""",
                    (
                        mid, cid, mtype,
                        f"Enrichment {mtype} for {model_code}" if result != "cancelled" else f"Enrichment cancelled {mtype} for {model_code}",
                        status,
                        result if result != "cancelled" else None,
                        created_at.strftime("%Y-%m-%d %H:%M:%S"),
                        (created_at + timedelta(hours=1)).strftime("%Y-%m-%d %H:%M:%S"),
                        started_at.strftime("%Y-%m-%d %H:%M:%S") if started_at else None,
                        completed_at.strftime("%Y-%m-%d %H:%M:%S") if completed_at else None,
                        cancel_reason,
                        202 if mid % 3 == 0 else 103,  # alternate between Technician Sun and Technician Wang
                    ),
                )
                mid += 1

        # Move base_created forward for next model so intervals don't overlap weirdly
        # (actually we want natural spacing — let base vary within the loop)

    # Add a few open/in_progress maintenance for realism
    for i in range(3):
        cursor.execute(
            """INSERT INTO maintenance_record
               (maintenance_id, component_id, maintenance_type, fault_description,
                status, result, created_at, sent_at, started_at, completed_at, cancel_reason, responsible_by)
               VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)""",
            (
                mid, 2009 + i, "corrective",
                f"Enrichment open work order #{i+1}",
                "open" if i < 2 else "in_progress", None,
                (datetime(2026, 7, 20) + timedelta(days=i)).strftime("%Y-%m-%d %H:%M:%S"),
                (datetime(2026, 7, 21) + timedelta(days=i)).strftime("%Y-%m-%d %H:%M:%S"),
                (datetime(2026, 7, 22)).strftime("%Y-%m-%d %H:%M:%S") if i == 2 else None,
                None, None,
                202,
            ),
        )
        mid += 1


# ===================================================================
# Maintenance releases — ~12
# ===================================================================
# release_id range: 8001-8012

def _insert_releases(cursor):
    # Release components that completed maintenance with 'repaired' or 'needs_rework'
    releases = [
        (8001, 2001, "2026-04-15", "Post-repair functional check passed", "Cleared for installation", 105, "Normal release after repair"),
        (8002, 2003, "2026-05-20", "Rework completed, re-inspection passed", "Cleared with monitoring recommendation", 203, "Post-rework release"),
        (8003, 2006, "2026-06-10", "Repair verified, bench test OK", "Cleared", 105, "Standard release"),
        (8004, 2010, "2026-06-25", "Post-repair inspection", "Cleared for service", 203, "Normal release"),
        (8005, 2013, "2026-05-05", "Sensor calibration verified", "Accuracy within spec", 105, "Calibration release"),
        (8006, 2017, "2026-04-30", "Fuel pump pressure test passed", "Cleared", 203, "Post-repair release"),
        (8007, 2022, "2026-06-15", "ECU firmware update verified", "Cleared", 105, "Firmware validation"),
        (8008, 2024, "2026-07-01", "Post-repair diagnostic passed", "Cleared with note", 203, "Conditional release"),
        (8009, 2027, "2026-05-25", "Structural inspection passed", "Cleared", 105, "Post-repair release"),
        (8010, 2032, "2026-06-20", "NAV calibration completed", "Positional accuracy restored", 203, "Calibration release"),
        (8011, 2008, "2026-07-10", "Actuator bench test passed", "Cleared", 105, "Standard release"),
        (8012, 2018, "2026-07-15", "Fuel system inspection passed", "Cleared for installation", 203, "Normal release"),
    ]
    for rid, cid, released, reason, conclusion, released_by, remark in releases:
        cursor.execute(
            """INSERT INTO maintenance_release_record
               (release_id, component_id, released_at, release_reason, check_conclusion, released_by, remark)
               VALUES (%s,%s,%s,%s,%s,%s,%s)""",
            (rid, cid, f"{released} 10:00:00", reason, conclusion, released_by, remark),
        )


# ===================================================================
# Flights — ~55 (existing 5 + ~50 enrichment)
# ===================================================================
# flight_id range: 9001-9055
# Spread across 3 aircraft, various mission types, varied durations

def _insert_flights(cursor):
    # Generate flights spanning 2026-01-15 to 2026-07-30
    flight_base = datetime(2026, 1, 15, 8, 0, 0)
    aircraft_cycle = [101, 102, 103]
    mission_types = ["test", "training", "patrol", "test", "training", "transport"]
    flight_count = 0

    for day_offset in range(0, 195, 3):  # every 3 days
        if flight_count >= 50:
            break
        aid = aircraft_cycle[flight_count % 3]
        mtype = mission_types[flight_count % len(mission_types)]
        takeoff = flight_base + timedelta(days=day_offset, hours=(flight_count * 2) % 8)
        # Duration varies: 1.0 - 4.5 hours
        duration_minutes = 60 + (flight_count * 47) % 210
        landing = takeoff + timedelta(minutes=duration_minutes)
        mission_no = f"FL-ENR-{flight_count + 1:04d}"

        cursor.execute(
            """INSERT INTO flight_log
               (flight_id, aircraft_id, mission_no, mission_type, takeoff_time, landing_time, remark)
               VALUES (%s,%s,%s,%s,%s,%s,%s)""",
            (
                9001 + flight_count, aid, mission_no, mtype,
                takeoff.strftime("%Y-%m-%d %H:%M:%S"),
                landing.strftime("%Y-%m-%d %H:%M:%S"),
                f"Enrichment flight: {mtype} mission on aircraft {aid}",
            ),
        )
        flight_count += 1


# ===================================================================
# Retirements — 18 (existing 2 + 16 enrichment)
# ===================================================================
# retirement_id range: 10001-10018
# 5 reasons with donut-friendly distribution:
#   达到设计寿命: 8 (44%)
#   不可修复损坏: 4 (22%)
#   疲劳开裂: 3 (17%)
#   腐蚀超标: 2 (11%)
#   技术淘汰: 1 (6%)

RETIREMENT_SPECS = [
    # (retirement_id, component_id, retired_at_offset_days, reason, approved_by)
    # base: 2026-01-05

    # --- 达到设计寿命 (8) ---
    (10001, 2004, 350, "达到设计寿命", 104),
    (10002, 2009, 360, "达到设计寿命", 104),
    (10003, 2014, 370, "达到设计寿命", 203),
    (10004, 2019, 355, "达到设计寿命", 104),
    (10005, 2025, 365, "达到设计寿命", 203),
    (10006, 2029, 345, "达到设计寿命", 104),
    (10007, 2034, 375, "达到设计寿命", 203),
    (10008, 2021, 385, "达到设计寿命", 104),

    # --- 不可修复损坏 (4) ---
    (10009, 2011, 280, "不可修复损坏", 203),
    (10010, 2023, 290, "不可修复损坏", 104),
    (10011, 2035, 310, "不可修复损坏", 203),
    (10012, 2007, 300, "不可修复损坏", 104),

    # --- 疲劳开裂 (3) ---
    (10013, 2015, 320, "疲劳开裂", 104),
    (10014, 2028, 330, "疲劳开裂", 203),
    (10015, 2031, 340, "疲劳开裂", 104),

    # --- 腐蚀超标 (2) ---
    (10016, 2003, 315, "腐蚀超标", 203),
    (10017, 2020, 335, "腐蚀超标", 104),

    # --- 技术淘汰 (1) ---
    (10018, 2016, 325, "技术淘汰", 203),
]


def _insert_retirements(cursor):
    for rid, cid, offset, reason, approver in RETIREMENT_SPECS:
        retired_at = (BASE_DATE + timedelta(days=offset)).strftime("%Y-%m-%d %H:%M:%S")
        remark = f"Enrichment retirement: {reason}"
        cursor.execute(
            """INSERT INTO retirement_record
               (retirement_id, component_id, source_maintenance_id, retired_at, reason, approved_by, remark)
               VALUES (%s,%s,NULL,%s,%s,%s,%s)""",
            (rid, cid, retired_at, reason, approver, remark),
        )
        # Update component status to 'retired'
        cursor.execute(
            "UPDATE component SET current_status = 'retired' WHERE component_id = %s",
            (cid,),
        )


# ===================================================================
# main
# ===================================================================


def get_connection():
    env = _merged_env()
    return pymysql.connect(
        host=env.get("DB_HOST", "127.0.0.1"),
        port=int(env.get("DB_PORT", "3306")),
        user=env.get("DB_USER", "root"),
        password=env.get("DB_PASSWORD", ""),
        database=env.get("DB_NAME", "aviation_maintenance"),
        charset=env.get("DB_CHARSET", "utf8mb4"),
    )


def main():
    parser = argparse.ArgumentParser(description="Enrich demo database for chart visualization")
    parser.add_argument("--reset", action="store_true", help="Delete enrichment data before re-inserting")
    args = parser.parse_args()

    conn = get_connection()
    try:
        cursor = conn.cursor()

        if args.reset:
            print("Resetting enrichment data...")
            delete_enrichment(cursor)
            conn.commit()
            print("Reset complete.\n")

        if enrichment_exists(cursor):
            print("Enrichment data already exists. Use --reset to re-insert.")
            return

        print("Starting enrichment...")
        enrich(cursor)
        conn.commit()
        print("\n✓ Enrichment complete! Refresh the Analytics page to see the charts.")
        print("  Added: 4 models, 3 operators, 36 components, 50 installations,")
        print("         ~80 maintenance records, 12 releases, 50 flights, 16 retirements")

    except Exception as exc:
        conn.rollback()
        print(f"\n✗ Error: {exc}")
        sys.exit(1)
    finally:
        conn.close()


if __name__ == "__main__":
    main()
