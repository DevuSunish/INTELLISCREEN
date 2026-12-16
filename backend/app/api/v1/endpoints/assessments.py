import os
import re
import tempfile
import wave
from pathlib import Path

from fastapi import APIRouter, Depends, File, HTTPException, Response, UploadFile
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session
from sqlalchemy.sql import func

from app.api.access import get_accessible_child, get_owned_assessment, owned_assessments
from app.api.deps import get_current_user
from app.assessment_content import (
    MULTIPLE_CHOICE,
    RECORDED_ACTIVITIES,
    SESSION_1,
    phonological_items,
    session_1_content,
    timed_item_ids,
)
from app.core.config import MAX_RECORDING_BYTES, RECORDINGS_DIR
from app.core.constants import (
    ACTIVITY_COMPLETED,
    ACTIVITY_FINISHED_STATUSES,
    ACTIVITY_IN_PROGRESS,
    ACTIVITY_NOT_STARTED,
    ACTIVITY_SKIPPED,
    ASSESSMENT_COMPLETED,
    ASSESSMENT_IN_PROGRESS,
    MARK_CORRECT,
    MARK_INCORRECT,
    MARK_NOT_ATTEMPTED,
    SCREENING_ACTIVITY_KEYS,
)
from app.db.database import get_db
from app.models.activity_status import ActivityStatus
from app.models.assessment import Assessment
from app.models.assessment_data import AudioRecording, ItemResponse
from app.models.child import ChildProfile
from app.models.user import User
from app.schemas.assessment import (
    ActivityStatusResponse,
    ActivityStatusUpdate,
    AssessmentCreate,
    AssessmentResponse,
    AssessmentStatusUpdate,
    AssessmentStatusValue,
    AudioRecordingOut,
    ItemResponseOut,
    ItemResponseUpdate,
)
from app.schemas.result import ScreeningResultResponse
from app.screening.adapter import ScreeningModelAdapter
from app.screening.dependencies import get_screening_adapter
from app.screening.service import run_screening

router = APIRouter(prefix="/assessments", tags=["Assessments"])


@router.post(
    "/",
    response_model=AssessmentResponse,
    status_code=201,
    responses={200: {"description": "An in-progress assessment already existed"}},
)
def start_assessment(
    assessment_data: AssessmentCreate,
    response: Response,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    """Start an assessment, or return the account's in-progress one for this child.

    Returning the open assessment makes retries safe and lets the app resume it.
    """
    get_accessible_child(db, user, assessment_data.child_id)

    open_assessment = (
        owned_assessments(db, user)
        .filter(
            Assessment.child_id == assessment_data.child_id,
            Assessment.assessment_type == assessment_data.assessment_type,
            Assessment.status == ASSESSMENT_IN_PROGRESS,
        )
        .order_by(Assessment.id.desc())
        .first()
    )
    if open_assessment is not None:
        if open_assessment.age_group != assessment_data.age_group:
            raise HTTPException(
                status_code=409,
                detail="An assessment for age group "
                f"{open_assessment.age_group or 'unknown'} is already in progress for "
                "this child. Complete or cancel it first.",
            )
        response.status_code = 200
        return open_assessment

    assessment = Assessment(
        child_id=assessment_data.child_id,
        user_id=user.id,
        assessment_type=assessment_data.assessment_type,
        status=ASSESSMENT_IN_PROGRESS,
        age_group=assessment_data.age_group,
        session=SESSION_1,
    )
    db.add(assessment)
    db.commit()
    db.refresh(assessment)
    return assessment


@router.get("/", response_model=list[AssessmentResponse])
def list_assessments(
    child_id: int | None = None,
    status: AssessmentStatusValue | None = None,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    query = owned_assessments(db, user)
    if child_id is not None:
        query = query.filter(Assessment.child_id == child_id)
    if status is not None:
        query = query.filter(Assessment.status == status)
    return query.order_by(Assessment.id).all()


@router.get("/{assessment_id}", response_model=AssessmentResponse)
def get_assessment(
    assessment_id: int,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    return get_owned_assessment(db, user, assessment_id)


@router.patch("/{assessment_id}/status", response_model=AssessmentResponse)
def update_assessment_status(
    assessment_id: int,
    update: AssessmentStatusUpdate,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    """Move an assessment through in_progress -> completed | cancelled.

    Repeating the current status is accepted so retried requests are harmless.
    """
    assessment = get_owned_assessment(db, user, assessment_id)

    if update.status == assessment.status:
        return assessment

    if assessment.status != ASSESSMENT_IN_PROGRESS:
        raise HTTPException(
            status_code=409,
            detail=f"A {assessment.status} assessment cannot change to {update.status}",
        )

    if update.status == ASSESSMENT_COMPLETED:
        finished = {
            activity.activity_key
            for activity in assessment.activities
            if activity.status in ACTIVITY_FINISHED_STATUSES
        }
        remaining = [key for key in SCREENING_ACTIVITY_KEYS if key not in finished]
        if remaining:
            raise HTTPException(
                status_code=409,
                detail="All activities must be completed or skipped first. Remaining: "
                + ", ".join(remaining),
            )
        assessment.completed_at = func.now()

    assessment.status = update.status
    db.commit()
    db.refresh(assessment)
    return assessment


@router.get(
    "/{assessment_id}/activities", response_model=list[ActivityStatusResponse]
)
def list_activity_statuses(
    assessment_id: int,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    return get_owned_assessment(db, user, assessment_id).activities


@router.put(
    "/{assessment_id}/activities/{activity_key}",
    response_model=ActivityStatusResponse,
)
def set_activity_status(
    assessment_id: int,
    activity_key: str,
    update: ActivityStatusUpdate,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    """Create or update the status of one activity (idempotent)."""
    if activity_key not in SCREENING_ACTIVITY_KEYS:
        raise HTTPException(status_code=422, detail="Unknown activity")

    assessment = get_owned_assessment(db, user, assessment_id)
    _require_in_progress(assessment)

    if update.status == ACTIVITY_COMPLETED:
        missing = _missing_for_completion(assessment, activity_key)
        if missing:
            raise HTTPException(
                status_code=409,
                detail="This module cannot be completed yet. Missing: "
                + "; ".join(missing),
            )

    def find_existing() -> ActivityStatus | None:
        return (
            db.query(ActivityStatus)
            .filter(
                ActivityStatus.assessment_id == assessment_id,
                ActivityStatus.activity_key == activity_key,
            )
            .first()
        )

    activity = find_existing()
    if activity is None:
        activity = ActivityStatus(
            assessment_id=assessment_id,
            activity_key=activity_key,
            status=update.status,
        )
        db.add(activity)
    else:
        activity.status = update.status
    assessment.updated_at = func.now()

    try:
        db.commit()
    except IntegrityError:
        # A concurrent request created the row first; apply the update to it.
        db.rollback()
        activity = find_existing()
        if activity is None:
            raise
        activity.status = update.status
        db.commit()

    db.refresh(activity)
    return activity


@router.post(
    "/{assessment_id}/screening",
    response_model=ScreeningResultResponse,
    status_code=201,
    responses={
        200: {"description": "A result was already saved; the model was not run again"},
        409: {"description": "The assessment is not completed"},
        502: {"description": "The model failed or returned invalid output; retry is allowed"},
        503: {"description": "No screening model is configured or it is unavailable"},
    },
)
def request_screening(
    assessment_id: int,
    response: Response,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
    adapter: ScreeningModelAdapter | None = Depends(get_screening_adapter),
):
    """Run the configured screening model for a completed assessment."""
    assessment = get_owned_assessment(db, user, assessment_id)
    result, created = run_screening(db, assessment, adapter)
    if not created:
        response.status_code = 200
    return result


def _require_in_progress(assessment: Assessment) -> None:
    if assessment.status != ASSESSMENT_IN_PROGRESS:
        raise HTTPException(
            status_code=409,
            detail=f"Activities of a {assessment.status} assessment cannot be changed",
        )


def _require_age_group(assessment: Assessment) -> str:
    if assessment.age_group is None:
        raise HTTPException(
            status_code=409,
            detail="This assessment was started before age groups existed and has no "
            "test content.",
        )
    return assessment.age_group


def _missing_for_completion(assessment: Assessment, activity_key: str) -> list[str]:
    """What still has to be recorded before a module counts as completed."""
    age_group = _require_age_group(assessment)
    responses = {response.item_id: response for response in assessment.responses}
    recorded = {recording.activity_key for recording in assessment.recordings}
    missing = []

    if activity_key == "phonological":
        unmarked = [
            item["question"]
            for item_id, item in phonological_items(age_group).items()
            if item_id not in responses or responses[item_id].mark is None
        ]
        if unmarked:
            missing.append(f"{len(unmarked)} item(s) not marked")

    for item_id, key in timed_item_ids(age_group).items():
        if key == activity_key and (
            item_id not in responses or responses[item_id].duration_ms is None
        ):
            missing.append(f"timer for {item_id}")

    if activity_key in RECORDED_ACTIVITIES and activity_key not in recorded:
        missing.append("audio recording")
    return missing


def _mark_activity_started(db: Session, assessment: Assessment, activity_key: str) -> None:
    """Saving data for a module moves it to in_progress; a skipped module is closed."""
    activity = next(
        (a for a in assessment.activities if a.activity_key == activity_key), None
    )
    if activity is not None and activity.status == ACTIVITY_SKIPPED:
        raise HTTPException(
            status_code=409,
            detail="This module was skipped. Resume it before recording data.",
        )
    if activity is None:
        # Answers are saved in parallel; another request may create this row first.
        try:
            with db.begin_nested():
                db.add(
                    ActivityStatus(
                        assessment_id=assessment.id,
                        activity_key=activity_key,
                        status=ACTIVITY_IN_PROGRESS,
                    )
                )
        except IntegrityError:
            pass
    elif activity.status == ACTIVITY_NOT_STARTED:
        activity.status = ACTIVITY_IN_PROGRESS


@router.get("/{assessment_id}/content")
def get_assessment_content(
    assessment_id: int,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    """Questions, passages and stimuli of the assessment's age group (Session 1)."""
    assessment = get_owned_assessment(db, user, assessment_id)
    return session_1_content(_require_age_group(assessment))


@router.get("/{assessment_id}/responses", response_model=list[ItemResponseOut])
def list_responses(
    assessment_id: int,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    return get_owned_assessment(db, user, assessment_id).responses


@router.put("/{assessment_id}/responses/{item_id}", response_model=ItemResponseOut)
def save_response(
    assessment_id: int,
    item_id: str,
    update: ItemResponseUpdate,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    """Create or replace the recorded response for one item (idempotent).

    Multiple-choice items are marked automatically from the chosen option.
    """
    assessment = get_owned_assessment(db, user, assessment_id)
    _require_in_progress(assessment)
    age_group = _require_age_group(assessment)

    items = phonological_items(age_group)
    timed = timed_item_ids(age_group)
    response_value, mark, duration_ms = None, None, None

    if item_id in items:
        activity_key = "phonological"
        item = items[item_id]
        if update.duration_ms is not None:
            raise HTTPException(status_code=422, detail="This item is not timed")
        if item["type"] == MULTIPLE_CHOICE and update.response is not None:
            options = [option["text"] for option in item["options"]]
            if update.response not in options:
                raise HTTPException(status_code=422, detail="Unknown option")
            response_value = update.response
            mark = MARK_CORRECT if update.response == item["expected"] else MARK_INCORRECT
        elif item["type"] == MULTIPLE_CHOICE:
            if update.mark != MARK_NOT_ATTEMPTED:
                raise HTTPException(
                    status_code=422,
                    detail="Choose an option or mark the item as not attempted",
                )
            mark = MARK_NOT_ATTEMPTED
        else:
            if update.response is not None:
                raise HTTPException(status_code=422, detail="Open items take a mark only")
            if update.mark is None:
                raise HTTPException(status_code=422, detail="A mark is required")
            mark = update.mark
    elif item_id in timed:
        activity_key = timed[item_id]
        if update.duration_ms is None or update.response is not None or update.mark:
            raise HTTPException(
                status_code=422, detail="Timed items take a duration only"
            )
        duration_ms = update.duration_ms
    else:
        raise HTTPException(status_code=404, detail="Unknown item for this assessment")

    _mark_activity_started(db, assessment, activity_key)

    def find_existing() -> ItemResponse | None:
        return (
            db.query(ItemResponse)
            .filter(
                ItemResponse.assessment_id == assessment_id,
                ItemResponse.item_id == item_id,
            )
            .first()
        )

    def apply(row: ItemResponse) -> None:
        row.response = response_value
        row.mark = mark
        row.duration_ms = duration_ms
        row.remarks = (update.remarks or "").strip() or None

    saved = find_existing()
    if saved is None:
        saved = ItemResponse(
            assessment_id=assessment_id, activity_key=activity_key, item_id=item_id
        )
        db.add(saved)
    apply(saved)

    try:
        db.commit()
    except IntegrityError:
        # A concurrent request saved the item first; apply this update to it.
        db.rollback()
        saved = find_existing()
        if saved is None:
            raise
        apply(saved)
        db.commit()

    db.refresh(saved)
    return saved


@router.get("/{assessment_id}/recordings", response_model=list[AudioRecordingOut])
def list_recordings(
    assessment_id: int,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    return get_owned_assessment(db, user, assessment_id).recordings


def _wav_duration_ms(path: Path) -> int:
    """Duration of a PCM WAV file; rejects anything that is not one."""
    try:
        with wave.open(str(path), "rb") as wav:
            rate = wav.getframerate()
            frame_size = wav.getsampwidth() * wav.getnchannels()
            frames = wav.getnframes()
    except (wave.Error, EOFError):
        raise HTTPException(status_code=422, detail="The file is not a WAV recording") from None
    if rate <= 0 or frame_size <= 0:
        raise HTTPException(status_code=422, detail="The file is not a WAV recording")
    # A recorder stopped abruptly can leave a placeholder length in the header.
    frames = min(frames, max(path.stat().st_size - 44, 0) // frame_size)
    return round(frames * 1000 / rate)


def _safe_name(value: str) -> str:
    """A participant code made safe to use as a folder or file name."""
    return re.sub(r"[^A-Za-z0-9._-]+", "_", value).strip("._") or "unknown"


def _recording_path(db: Session, assessment: Assessment, activity_key: str) -> Path:
    """Where a recording is stored, relative to RECORDINGS_DIR:

    <code>/assessment_<id>_<session>_ages-<group>_<date>/<code>_<session>_<module>.wav

    One folder per child (participant code), one subfolder per assessment, and
    the code in every file name so files stay identifiable when copied elsewhere.
    The assessment id keeps folders distinct even if two codes sanitize alike.
    """
    child = db.get(ChildProfile, assessment.child_id)
    code = _safe_name(child.participant_code)
    session = assessment.session or SESSION_1
    started = assessment.created_at.date().isoformat()
    folder = f"assessment_{assessment.id}_{session}_ages-{assessment.age_group}_{started}"
    return Path(code) / folder / f"{code}_{session}_{activity_key}.wav"


@router.put("/{assessment_id}/recordings/{activity_key}", response_model=AudioRecordingOut)
async def upload_recording(
    assessment_id: int,
    activity_key: str,
    file: UploadFile = File(...),
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    """Store the WAV recording of a module on disk, replacing an earlier one."""
    if activity_key not in RECORDED_ACTIVITIES:
        raise HTTPException(status_code=422, detail="This activity is not recorded")
    assessment = get_owned_assessment(db, user, assessment_id)
    _require_in_progress(assessment)
    _require_age_group(assessment)

    relative = _recording_path(db, assessment, activity_key)
    target = RECORDINGS_DIR / relative
    target.parent.mkdir(parents=True, exist_ok=True)

    # Write to a temporary file first so a failed upload never damages a saved one.
    fd, temp_name = tempfile.mkstemp(dir=target.parent, suffix=".part")
    temp = Path(temp_name)
    try:
        size = 0
        with os.fdopen(fd, "wb") as out:
            while chunk := await file.read(1024 * 1024):
                size += len(chunk)
                if size > MAX_RECORDING_BYTES:
                    raise HTTPException(status_code=413, detail="Recording is too large")
                out.write(chunk)
        duration_ms = _wav_duration_ms(temp)

        _mark_activity_started(db, assessment, activity_key)
        recording = (
            db.query(AudioRecording)
            .filter(
                AudioRecording.assessment_id == assessment_id,
                AudioRecording.activity_key == activity_key,
            )
            .first()
        )
        if recording is None:
            recording = AudioRecording(
                assessment_id=assessment_id, activity_key=activity_key
            )
            db.add(recording)
        # A recording saved under an older folder layout is replaced, not kept twice.
        replaced = recording.file_path if recording.file_path != relative.as_posix() else None
        recording.file_path = relative.as_posix()
        recording.content_type = "audio/wav"
        recording.size_bytes = size
        recording.duration_ms = duration_ms
        os.replace(temp, target)
        db.commit()
        if replaced:
            (RECORDINGS_DIR / replaced).unlink(missing_ok=True)
    finally:
        temp.unlink(missing_ok=True)

    db.refresh(recording)
    return recording
