/// Shared vocabulary used by models, endpoints, and the Flutter client.
library;

/// Participant codes of the four shared demonstration profiles.
const List<String> demoParticipantCodes = [
  'demo-1',
  'demo-2',
  'demo-3',
  'demo-4',
];

/// Seed data for the four shared demonstration profiles.
const List<({String participantCode, int ageYears})> demoProfiles = [
  (participantCode: 'demo-1', ageYears: 7),
  (participantCode: 'demo-2', ageYears: 6),
  (participantCode: 'demo-3', ageYears: 5),
  (participantCode: 'demo-4', ageYears: 8),
];

const String assessmentTypeScreening = 'screening';

/// Assessment lifecycle. "Not started" is represented by the absence of an assessment.
const String assessmentInProgress = 'in_progress';
const String assessmentCompleted = 'completed';
const String assessmentCancelled = 'cancelled';
const List<String> assessmentStatuses = [
  assessmentInProgress,
  assessmentCompleted,
  assessmentCancelled,
];

/// Activity lifecycle within an assessment.
const String activityNotStarted = 'not_started';
const String activityInProgress = 'in_progress';
const String activityCompleted = 'completed';

/// The assessor chose not to administer the module; it carries no data.
const String activitySkipped = 'skipped';
const List<String> activityStatuses = [
  activityNotStarted,
  activityInProgress,
  activityCompleted,
  activitySkipped,
];

/// An assessment can be completed once every activity is in one of these states.
const List<String> activityFinishedStatuses = [
  activityCompleted,
  activitySkipped,
];

/// Assessor marking of phonological items: CORRECT (1), INCORRECT (0),
/// NOT ATTEMPTED (null). No totals are computed.
const String markCorrect = 'correct';
const String markIncorrect = 'incorrect';
const String markNotAttempted = 'not_attempted';
const List<String> marks = [markCorrect, markIncorrect, markNotAttempted];

/// Account roles accepted at registration.
const List<String> userRoles = ['parent', 'assessor'];

/// How long an invitation link to a child can be used.
const Duration inviteLifetime = Duration(days: 7);

/// Stable keys of the five screening activities; they match the Flutter catalog.
const List<String> screeningActivityKeys = [
  'handwriting',
  'reading',
  'phonological',
  'ran',
  'memory',
];

/// Screening-model inference for a completed assessment.
/// NULL means inference was never requested.
const String inferencePending = 'pending';
const String inferenceCompleted = 'completed';
const String inferenceFailed = 'failed';
const List<String> inferenceStatuses = [
  inferencePending,
  inferenceCompleted,
  inferenceFailed,
];
