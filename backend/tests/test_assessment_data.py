from pathlib import Path

from fastapi.testclient import TestClient

from app.assessment_content import AGE_GROUPS, phonological_items, timed_item_ids
from app.core.config import RECORDINGS_DIR
from app.models.assessment_data import AudioRecording
from tests.conftest import (
    ACTIVITY_KEYS,
    API,
    demo_child_id,
    record_module_data,
    start_assessment,
    upload_recording,
    wav_bytes,
)


def _new_assessment(client: TestClient, headers, age_group: str = "5-7") -> int:
    return start_assessment(client, headers, demo_child_id(client, headers), age_group)["id"]


def _save(client: TestClient, headers, assessment_id: int, item_id: str, body: dict):
    return client.put(
        f"{API}/assessments/{assessment_id}/responses/{item_id}", json=body, headers=headers
    )


def _activity(client: TestClient, headers, assessment_id: int, key: str, status: str):
    return client.put(
        f"{API}/assessments/{assessment_id}/activities/{key}",
        json={"status": status},
        headers=headers,
    )


def test_assessment_stores_age_group_and_session(client: TestClient, headers):
    assessment = start_assessment(client, headers, demo_child_id(client, headers), "8-10")
    assert assessment["age_group"] == "8-10"
    assert assessment["session"] == "S01"


def test_age_group_is_required_and_validated(client: TestClient, headers):
    child_id = demo_child_id(client, headers)
    url = f"{API}/assessments/"
    assert client.post(url, json={"child_id": child_id}, headers=headers).status_code == 422
    assert (
        client.post(url, json={"child_id": child_id, "age_group": "3-4"}, headers=headers)
        .status_code
        == 422
    )


def test_open_assessment_with_other_age_group_is_not_replaced(client: TestClient, headers):
    child_id = demo_child_id(client, headers)
    first = start_assessment(client, headers, child_id, "5-7")["id"]
    conflict = client.post(
        f"{API}/assessments/", json={"child_id": child_id, "age_group": "8-10"}, headers=headers
    )
    assert conflict.status_code == 409
    assert start_assessment(client, headers, child_id, "5-7")["id"] == first


def test_content_matches_the_age_group(client: TestClient, headers):
    for age_group in AGE_GROUPS:
        assessment_id = start_assessment(
            client, headers, demo_child_id(client, headers, "demo-1"), age_group
        )["id"]
        content = client.get(f"{API}/assessments/{assessment_id}/content", headers=headers)
        assert content.status_code == 200
        body = content.json()
        assert body["age_group"] == age_group and body["session"] == "S01"
        assert body["handwriting"]["copy"]["id"] == f"HW_{age_group}_S01_COPY"
        assert body["reading"]["id"] == f"R_{age_group}_S01"
        client.patch(
            f"{API}/assessments/{assessment_id}/status",
            json={"status": "cancelled"},
            headers=headers,
        )

    content = client.get(
        f"{API}/assessments/{_new_assessment(client, headers)}/content", headers=headers
    ).json()
    assert content["reading"]["passage"] == (
        "Mia has a little cat. The cat is white and soft. It likes to play with a red ball."
    )
    assert len(content["ran"]["rows"]) == 3 and all(len(r) == 5 for r in content["ran"]["rows"])
    assert [len(level["trials"]) for level in content["memory"]["levels"]] == [3, 3, 2]


def test_multiple_choice_is_marked_automatically(client: TestClient, headers):
    assessment_id = _new_assessment(client, headers)
    right = _save(client, headers, assessment_id, "PA_5-7_S01_Q1", {"response": "Hat", "remarks": " quick "})
    assert right.status_code == 200
    assert right.json()["mark"] == "correct"
    assert right.json()["remarks"] == "quick"

    # The client cannot override the automatic mark; re-saving replaces the answer.
    wrong = _save(
        client, headers, assessment_id, "PA_5-7_S01_Q1", {"response": "Sun", "mark": "correct"}
    )
    assert wrong.json()["mark"] == "incorrect"
    assert wrong.json()["id"] == right.json()["id"]

    assert _save(client, headers, assessment_id, "PA_5-7_S01_Q1", {"response": "Cow"}).status_code == 422
    assert _save(client, headers, assessment_id, "PA_5-7_S01_Q1", {}).status_code == 422
    skipped = _save(client, headers, assessment_id, "PA_5-7_S01_Q1", {"mark": "not_attempted"})
    assert skipped.json()["mark"] == "not_attempted"
    assert skipped.json()["response"] is None


def test_open_items_take_an_assessor_mark(client: TestClient, headers):
    assessment_id = _new_assessment(client, headers)
    assert _save(client, headers, assessment_id, "PA_5-7_S01_Q4", {}).status_code == 422
    assert (
        _save(client, headers, assessment_id, "PA_5-7_S01_Q4", {"response": "s"}).status_code
        == 422
    )
    assert (
        _save(client, headers, assessment_id, "PA_5-7_S01_Q4", {"mark": "maybe"}).status_code
        == 422
    )
    saved = _save(client, headers, assessment_id, "PA_5-7_S01_Q4", {"mark": "incorrect"})
    assert saved.status_code == 200 and saved.json()["mark"] == "incorrect"


def test_items_must_belong_to_the_assessment(client: TestClient, headers):
    assessment_id = _new_assessment(client, headers, "5-7")
    # An 8-10 item does not belong to a 5-7 assessment.
    assert (
        _save(client, headers, assessment_id, "PA_8-10_S01_Q1", {"response": "Night"}).status_code
        == 404
    )
    assert (
        _save(client, headers, assessment_id, "HW_5-7_S01_COPY", {"mark": "correct"}).status_code
        == 422
    )
    assert (
        _save(client, headers, assessment_id, "HW_5-7_S01_COPY", {"duration_ms": 0}).status_code
        == 422
    )


def test_saving_data_starts_the_module(client: TestClient, headers):
    assessment_id = _new_assessment(client, headers)
    _save(client, headers, assessment_id, "HW_5-7_S01_COPY", {"duration_ms": 42000})
    activities = client.get(f"{API}/assessments/{assessment_id}/activities", headers=headers)
    assert [(a["activity_key"], a["status"]) for a in activities.json()] == [
        ("handwriting", "in_progress")
    ]


def test_module_cannot_complete_without_its_data(client: TestClient, headers):
    assessment_id = _new_assessment(client, headers)
    for key in ACTIVITY_KEYS:
        early = _activity(client, headers, assessment_id, key, "completed")
        assert early.status_code == 409, key
        assert "Missing" in early.json()["detail"]

    # One unmarked phonological item still blocks completion.
    items = list(phonological_items("5-7"))
    for item_id in items[:-1]:
        _save(client, headers, assessment_id, item_id, {"mark": "not_attempted"})
    assert _activity(client, headers, assessment_id, "phonological", "completed").status_code == 409
    _save(client, headers, assessment_id, items[-1], {"mark": "correct"})
    assert _activity(client, headers, assessment_id, "phonological", "completed").status_code == 200

    # RAN needs both its timer and its recording.
    ran_timer = next(i for i, key in timed_item_ids("5-7").items() if key == "ran")
    _save(client, headers, assessment_id, ran_timer, {"duration_ms": 30000})
    assert _activity(client, headers, assessment_id, "ran", "completed").status_code == 409
    upload_recording(client, headers, assessment_id, "ran")
    assert _activity(client, headers, assessment_id, "ran", "completed").status_code == 200


def test_assessment_completes_with_skipped_modules(client: TestClient, headers):
    assessment_id = _new_assessment(client, headers)
    record_module_data(client, headers, assessment_id, "reading")
    assert _activity(client, headers, assessment_id, "reading", "completed").status_code == 200
    for key in ("handwriting", "phonological", "ran"):
        assert _activity(client, headers, assessment_id, key, "skipped").status_code == 200

    url = f"{API}/assessments/{assessment_id}/status"
    early = client.patch(url, json={"status": "completed"}, headers=headers)
    assert early.status_code == 409
    assert "memory" in early.json()["detail"]

    assert _activity(client, headers, assessment_id, "memory", "skipped").status_code == 200
    done = client.patch(url, json={"status": "completed"}, headers=headers)
    assert done.status_code == 200
    statuses = {a["activity_key"]: a["status"] for a in done.json()["activities"]}
    assert statuses == {
        "reading": "completed",
        "handwriting": "skipped",
        "phonological": "skipped",
        "ran": "skipped",
        "memory": "skipped",
    }


def test_skipped_module_rejects_data_until_resumed(client: TestClient, headers):
    assessment_id = _new_assessment(client, headers)
    _activity(client, headers, assessment_id, "handwriting", "skipped")
    blocked = _save(client, headers, assessment_id, "HW_5-7_S01_COPY", {"duration_ms": 1000})
    assert blocked.status_code == 409
    _activity(client, headers, assessment_id, "handwriting", "in_progress")
    assert (
        _save(client, headers, assessment_id, "HW_5-7_S01_COPY", {"duration_ms": 1000}).status_code
        == 200
    )


def test_recording_is_stored_on_disk_and_replaced(client: TestClient, headers):
    assessment_id = _new_assessment(client, headers)
    first = upload_recording(client, headers, assessment_id, "reading", wav_bytes(1.0))
    assert first.status_code == 200
    assert first.json()["duration_ms"] == 1000
    path = Path(RECORDINGS_DIR) / first.json()["file_path"]
    assert path.is_file()

    second = upload_recording(client, headers, assessment_id, "reading", wav_bytes(2.0))
    assert second.json()["id"] == first.json()["id"]
    assert second.json()["duration_ms"] == 2000
    assert path.stat().st_size == second.json()["size_bytes"]

    listed = client.get(f"{API}/assessments/{assessment_id}/recordings", headers=headers)
    assert [r["activity_key"] for r in listed.json()] == ["reading"]


def test_recordings_are_organized_by_child_code(client: TestClient, headers, db_session):
    child = client.post(
        f"{API}/children/",
        json={"participant_code": "P 01/a", "age_years": 9},
        headers=headers,
    ).json()
    assessment = start_assessment(client, headers, child["id"], "8-10")
    date = assessment["created_at"][:10]

    paths = [
        upload_recording(client, headers, assessment["id"], key).json()["file_path"]
        for key in ("reading", "ran", "memory")
    ]
    folder = f"P_01_a/assessment_{assessment['id']}_S01_ages-8-10_{date}"
    assert paths == [
        f"{folder}/P_01_a_S01_reading.wav",
        f"{folder}/P_01_a_S01_ran.wav",
        f"{folder}/P_01_a_S01_memory.wav",
    ]
    assert all((Path(RECORDINGS_DIR) / path).is_file() for path in paths)

    # A recording stored under the earlier layout is moved on re-recording.
    old = Path(RECORDINGS_DIR) / f"assessment_{assessment['id']}" / "reading.wav"
    old.parent.mkdir(parents=True, exist_ok=True)
    old.write_bytes(wav_bytes())
    db_session.execute(
        AudioRecording.__table__.update()
        .where(AudioRecording.assessment_id == assessment["id"])
        .where(AudioRecording.activity_key == "reading")
        .values(file_path=f"assessment_{assessment['id']}/reading.wav")
    )
    db_session.commit()
    again = upload_recording(client, headers, assessment["id"], "reading").json()
    assert again["file_path"] == paths[0]
    assert not old.exists()


def test_invalid_recordings_are_rejected(client: TestClient, headers):
    assessment_id = _new_assessment(client, headers)
    assert upload_recording(client, headers, assessment_id, "reading", b"not audio").status_code == 422
    assert upload_recording(client, headers, assessment_id, "phonological").status_code == 422
    assert client.get(f"{API}/assessments/{assessment_id}/recordings", headers=headers).json() == []


def test_finished_assessment_is_read_only(client: TestClient, headers):
    assessment_id = _new_assessment(client, headers)
    _save(client, headers, assessment_id, "PA_5-7_S01_Q1", {"response": "Hat"})
    client.patch(
        f"{API}/assessments/{assessment_id}/status", json={"status": "cancelled"}, headers=headers
    )
    assert _save(client, headers, assessment_id, "PA_5-7_S01_Q1", {"response": "Sun"}).status_code == 409
    assert upload_recording(client, headers, assessment_id, "reading").status_code == 409
    saved = client.get(f"{API}/assessments/{assessment_id}/responses", headers=headers).json()
    assert [(r["item_id"], r["response"], r["mark"]) for r in saved] == [
        ("PA_5-7_S01_Q1", "Hat", "correct")
    ]


def test_assessment_data_is_private_to_its_account(client: TestClient, headers, other_headers):
    assessment_id = _new_assessment(client, headers)
    base = f"{API}/assessments/{assessment_id}"
    assert client.get(f"{base}/content", headers=other_headers).status_code == 404
    assert client.get(f"{base}/responses", headers=other_headers).status_code == 404
    assert client.get(f"{base}/recordings", headers=other_headers).status_code == 404
    assert (
        _save(client, other_headers, assessment_id, "PA_5-7_S01_Q1", {"response": "Hat"}).status_code
        == 404
    )
    assert upload_recording(client, other_headers, assessment_id, "reading").status_code == 404
    assert client.get(f"{base}/responses").status_code == 401


def test_child_profile_stores_gender_and_grade(client: TestClient, headers):
    created = client.post(
        f"{API}/children/",
        json={"participant_code": "  P-101 ", "age_years": 9, "gender": "Female", "grade": "Grade 4"},
        headers=headers,
    )
    assert created.status_code == 201
    child = created.json()
    assert (child["participant_code"], child["gender"], child["grade"]) == (
        "P-101",
        "Female",
        "Grade 4",
    )
    assert (
        client.post(f"{API}/children/", json={"participant_code": "  "}, headers=headers).status_code
        == 422
    )
