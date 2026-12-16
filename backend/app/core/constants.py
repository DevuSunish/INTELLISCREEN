"""Shared vocabulary used by models, schemas, endpoints and the Flutter client."""

# Participant codes of the four shared demonstration profiles.
DEMO_PARTICIPANT_CODES = ("demo-1", "demo-2", "demo-3", "demo-4")

ASSESSMENT_TYPE_SCREENING = "screening"

# Assessment lifecycle. "Not started" is represented by the absence of an assessment.
ASSESSMENT_IN_PROGRESS = "in_progress"
ASSESSMENT_COMPLETED = "completed"
ASSESSMENT_CANCELLED = "cancelled"
ASSESSMENT_STATUSES = (
    ASSESSMENT_IN_PROGRESS,
    ASSESSMENT_COMPLETED,
    ASSESSMENT_CANCELLED,
)

# Activity lifecycle within an assessment.
ACTIVITY_NOT_STARTED = "not_started"
ACTIVITY_IN_PROGRESS = "in_progress"
ACTIVITY_COMPLETED = "completed"
# The assessor chose not to administer the module; it carries no data.
ACTIVITY_SKIPPED = "skipped"
ACTIVITY_STATUSES = (
    ACTIVITY_NOT_STARTED,
    ACTIVITY_IN_PROGRESS,
    ACTIVITY_COMPLETED,
    ACTIVITY_SKIPPED,
)
# An assessment can be completed once every activity is in one of these states.
ACTIVITY_FINISHED_STATUSES = (ACTIVITY_COMPLETED, ACTIVITY_SKIPPED)

# Assessor marking of phonological items: CORRECT (1), INCORRECT (0),
# NOT ATTEMPTED (null). No totals are computed.
MARK_CORRECT = "correct"
MARK_INCORRECT = "incorrect"
MARK_NOT_ATTEMPTED = "not_attempted"
MARKS = (MARK_CORRECT, MARK_INCORRECT, MARK_NOT_ATTEMPTED)

# Stable keys of the five screening activities; they match the Flutter catalog.
SCREENING_ACTIVITY_KEYS = ("handwriting", "reading", "phonological", "ran", "memory")

# Screening-model inference for a completed assessment. NULL means inference was
# never requested. A saved result is the ScreeningResult row itself.
INFERENCE_PENDING = "pending"
INFERENCE_COMPLETED = "completed"
INFERENCE_FAILED = "failed"
INFERENCE_STATUSES = (INFERENCE_PENDING, INFERENCE_COMPLETED, INFERENCE_FAILED)
