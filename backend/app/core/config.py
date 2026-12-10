import os
from pathlib import Path

from dotenv import load_dotenv

APP_NAME = "INTELLISCREEN"
APP_VERSION = "1.0.0"
API_V1_PREFIX = "/api/v1"

DEBUG = True

# The backend directory, so the default database and secret file do not depend
# on the directory uvicorn happens to be started from.
BACKEND_DIR = Path(__file__).resolve().parents[2]

# Settings may be kept in backend/.env (git-ignored); real environment variables win.
load_dotenv(BACKEND_DIR / ".env")


def _normalize_database_url(url: str) -> str:
    """Use the psycopg (v3) driver for PostgreSQL URLs such as Neon's."""
    for prefix in ("postgres://", "postgresql://"):
        if url.startswith(prefix):
            return "postgresql+psycopg://" + url[len(prefix):]
    return url


# PostgreSQL (e.g. Neon) via DATABASE_URL. The SQLite file is a temporary fallback
# for when no PostgreSQL URL is configured.
DATABASE_URL = _normalize_database_url(
    os.environ.get("DATABASE_URL")
    or os.environ.get("INTELLISCREEN_DATABASE_URL")
    or f"sqlite:///{BACKEND_DIR / 'intelliscreen.db'}"
)

# Audio recordings (WAV) are stored on this machine's disk; the database keeps
# their metadata and relative path.
RECORDINGS_DIR = Path(
    os.environ.get("INTELLISCREEN_RECORDINGS_DIR", BACKEND_DIR / "recordings")
)
MAX_RECORDING_BYTES = 200 * 1024 * 1024

# Signing secret for access tokens. Set INTELLISCREEN_TOKEN_SECRET in production;
# otherwise a random secret is generated once into this git-ignored file.
TOKEN_SECRET_FILE = BACKEND_DIR / ".intelliscreen_secret"
ACCESS_TOKEN_EXPIRE_MINUTES = int(
    os.environ.get("INTELLISCREEN_ACCESS_TOKEN_EXPIRE_MINUTES", 60 * 24 * 7)  # 7 days
)
PASSWORD_HASH_ITERATIONS = int(
    os.environ.get("INTELLISCREEN_PASSWORD_HASH_ITERATIONS", 600_000)
)

# Local origins allowed to call the API from a browser (Flutter web debug runs).
CORS_ORIGIN_REGEX = r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$"

# Screening model adapter as "package.module:factory". Unset means no model is
# connected; the rest of the application works without one.
SCREENING_ADAPTER = os.environ.get("INTELLISCREEN_SCREENING_ADAPTER", "").strip()
