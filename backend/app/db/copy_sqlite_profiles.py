"""Copy child profiles from the old SQLite file into the configured database.

Only `child_profiles` held data when the project moved to PostgreSQL (users,
assessments and results were empty), so only profiles are copied. The SQLite
file is opened read-only and never modified. Demo profiles are skipped (startup
seeds them) and profiles whose participant code already exists are left alone.

Usage, from backend/ with DATABASE_URL set (e.g. in backend/.env):

    python -m app.db.copy_sqlite_profiles --owner-email you@example.com

Profiles without an owner are hidden by the API, so --owner-email assigns them
to that (already registered) account. Without it they are copied unowned.
"""

import argparse
import sqlite3

from app.core.config import BACKEND_DIR, DATABASE_URL
from app.core.constants import DEMO_PARTICIPANT_CODES
from app.db.database import SessionLocal
from app.db.init_db import init_db
from app.models.child import ChildProfile
from app.models.user import User
from app.schemas.auth import normalize_email


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--sqlite", default=str(BACKEND_DIR / "intelliscreen.db"))
    parser.add_argument("--owner-email", help="account that should own unowned profiles")
    args = parser.parse_args()

    if DATABASE_URL.startswith("sqlite"):
        raise SystemExit("DATABASE_URL is not set to PostgreSQL; nothing to copy into.")

    source = sqlite3.connect(f"file:{args.sqlite}?mode=ro", uri=True)
    for table in ("users", "assessments", "screening_results", "activity_statuses"):
        count = source.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]
        if count:
            print(f"Note: {table} has {count} row(s) in SQLite; they are not copied.")
    rows = source.execute(
        "SELECT participant_code, age_years FROM child_profiles ORDER BY id"
    ).fetchall()
    source.close()

    init_db()
    db = SessionLocal()
    try:
        owner_id = None
        if args.owner_email:
            email = normalize_email(args.owner_email)
            owner = db.query(User).filter(User.email == email).first()
            if owner is None:
                raise SystemExit(f"No account {args.owner_email}; register it in the app first.")
            owner_id = owner.id

        copied = 0
        for code, age in rows:
            if code in DEMO_PARTICIPANT_CODES:
                continue
            if db.query(ChildProfile).filter(ChildProfile.participant_code == code).first():
                print(f"Skipped {code}: already present.")
                continue
            db.add(ChildProfile(participant_code=code, age_years=age, owner_id=owner_id))
            copied += 1
            print(f"Copied {code} (age {age}).")
        db.commit()
        print(f"Done: {copied} profile(s) copied.")
    finally:
        db.close()


if __name__ == "__main__":
    main()
