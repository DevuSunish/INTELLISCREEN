import os

import tempfile

# Configure an isolated database and test secrets before the app is imported, so
# tests never touch the developer's database. TEST_DATABASE_URL selects a separate
# PostgreSQL database (all its tables are dropped); otherwise in-memory SQLite.
TEST_DATABASE_URL = os.environ.get("TEST_DATABASE_URL", "sqlite://")
os.environ["DATABASE_URL"] = TEST_DATABASE_URL
os.environ["INTELLISCREEN_TOKEN_SECRET"] = "test-only-secret"
os.environ["INTELLISCREEN_PASSWORD_HASH_ITERATIONS"] = "1000"
os.environ["INTELLISCREEN_RECORDINGS_DIR"] = tempfile.mkdtemp(prefix="intelliscreen-test-")

import io  # noqa: E402
import uuid  # noqa: E402
import wave  # noqa: E402

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402

from app.db.database import Base, SessionLocal, engine  # noqa: E402
from app.main import app  # noqa: E402

from app.assessment_content import phonological_items, timed_item_ids  # noqa: E402
from app.core.config import DATABASE_URL  # noqa: E402

assert DATABASE_URL.split("://")[1] == TEST_DATABASE_URL.split("://")[1], (
    "tests must run against the test database"
)

API = "/api/v1"
ACTIVITY_KEYS = ("handwriting", "reading", "phonological", "ran", "memory")


@pytest.fixture
def client():
    Base.metadata.drop_all(bind=engine)
    # Entering the client runs the app's startup, which creates tables and seeds.
    with TestClient(app) as test_client:
        yield test_client
    Base.metadata.drop_all(bind=engine)


@pytest.fixture
def db_session():
    session = SessionLocal()
    try:
        yield session
    finally:
        session.close()


def register(client: TestClient, email: str | None = None, password: str = "safePassword123"):
    email = email or f"user_{uuid.uuid4().hex[:8]}@example.com"
    response = client.post(
        f"{API}/auth/register",
        json={"full_name": "Test Assessor", "email": email, "password": password},
    )
    assert response.status_code == 201, response.text
    return response.json()


def auth_headers(client: TestClient) -> dict[str, str]:
    return {"Authorization": f"Bearer {register(client)['access_token']}"}


@pytest.fixture
def headers(client: TestClient) -> dict[str, str]:
    return auth_headers(client)


@pytest.fixture
def other_headers(client: TestClient) -> dict[str, str]:
    return auth_headers(client)


def demo_child_id(client: TestClient, headers: dict[str, str], code: str = "demo-1") -> int:
    children = client.get(f"{API}/children/", headers=headers).json()
    return next(child["id"] for child in children if child["participant_code"] == code)


def start_assessment(
    client: TestClient, headers: dict[str, str], child_id: int, age_group: str = "5-7"
) -> dict:
    response = client.post(
        f"{API}/assessments/",
        json={"child_id": child_id, "age_group": age_group},
        headers=headers,
    )
    assert response.status_code in (200, 201), response.text
    return response.json()


def wav_bytes(seconds: float = 0.5, rate: int = 16000) -> bytes:
    buffer = io.BytesIO()
    with wave.open(buffer, "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(rate)
        wav.writeframes(b"\x00\x00" * int(seconds * rate))
    return buffer.getvalue()


def upload_recording(client: TestClient, headers, assessment_id: int, key: str, data=None):
    return client.put(
        f"{API}/assessments/{assessment_id}/recordings/{key}",
        files={"file": (f"{key}.wav", data if data is not None else wav_bytes(), "audio/wav")},
        headers=headers,
    )


def record_module_data(
    client: TestClient, headers, assessment_id: int, key: str, age_group: str = "5-7"
):
    """Record everything a module needs before it can be completed."""
    url = f"{API}/assessments/{assessment_id}/responses"
    if key == "phonological":
        for item_id in phonological_items(age_group):
            response = client.put(
                f"{url}/{item_id}", json={"mark": "not_attempted"}, headers=headers
            )
            assert response.status_code == 200, response.text
    for item_id, item_key in timed_item_ids(age_group).items():
        if item_key == key:
            response = client.put(
                f"{url}/{item_id}", json={"duration_ms": 1500}, headers=headers
            )
            assert response.status_code == 200, response.text
    if key in ("reading", "ran", "memory"):
        response = upload_recording(client, headers, assessment_id, key)
        assert response.status_code == 200, response.text


def complete_all_activities(client: TestClient, headers: dict[str, str], assessment_id: int):
    for key in ACTIVITY_KEYS:
        record_module_data(client, headers, assessment_id, key)
        response = client.put(
            f"{API}/assessments/{assessment_id}/activities/{key}",
            json={"status": "completed"},
            headers=headers,
        )
        assert response.status_code == 200, response.text


def complete_assessment(client: TestClient, headers: dict[str, str], child_id: int) -> int:
    assessment_id = start_assessment(client, headers, child_id)["id"]
    complete_all_activities(client, headers, assessment_id)
    response = client.patch(
        f"{API}/assessments/{assessment_id}/status",
        json={"status": "completed"},
        headers=headers,
    )
    assert response.status_code == 200, response.text
    return assessment_id
