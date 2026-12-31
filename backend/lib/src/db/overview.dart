/// Easy-to-read views of the saved data, for looking at it in the Neon console
/// (Tables page, schema "overview"). The app never reads them. They hold no
/// data of their own, so they are rebuilt each time the server starts.
///
/// Password hashes and the pictures themselves are left out on purpose.
const overviewViews = <String, String>{
  'users': '''
    SELECT u.id AS user_id, u.full_name AS name, u.email, u.role,
      CASE WHEN u.google_linked THEN 'Google' ELSE 'Password' END AS sign_in,
      (SELECT count(*) FROM public.child_profiles c WHERE c.owner_id = u.id)
        + (SELECT count(*) FROM public.child_access x WHERE x.assessor_id = u.id)
        AS children,
      (SELECT count(*) FROM public.assessments a WHERE a.user_id = u.id)
        AS assessments,
      u.created_at::date AS joined
    FROM public.users u ORDER BY u.id DESC''',
  'children': '''
    SELECT c.id AS child_id, c.participant_code AS child, c.age_years AS age,
      c.grade, c.gender, p.email AS parent,
      (SELECT string_agg(s.email, ', ' ORDER BY s.email)
        FROM public.child_access x JOIN public.users s ON s.id = x.assessor_id
        WHERE x.child_id = c.id) AS assessors,
      (SELECT count(*) FROM public.assessments a WHERE a.child_id = c.id)
        AS assessments,
      (SELECT count(*) FROM public.assessments a
        WHERE a.child_id = c.id AND a.status = 'completed') AS completed,
      c.audio_consent_at IS NOT NULL AS audio_consent,
      c.photo_consent_at IS NOT NULL AS photo_consent,
      c.transcript_consent_at IS NOT NULL AS speech_to_text_consent,
      c.created_at::date AS added
    FROM public.child_profiles c LEFT JOIN public.users p ON p.id = c.owner_id
    ORDER BY c.id DESC''',
  'assessments': '''
    SELECT a.id AS assessment_id, c.participant_code AS child,
      u.email AS done_by, a.age_group, a.session,
      replace(a.status, '_', ' ') AS status,
      (SELECT count(*) FROM public.activity_statuses s
        WHERE s.assessment_id = a.id AND s.status = 'completed')
        AS modules_completed,
      (SELECT count(*) FROM public.item_responses r
        WHERE r.assessment_id = a.id) AS answers,
      (SELECT count(*) FROM public.item_responses r
        WHERE r.assessment_id = a.id AND r.mark = 'correct') AS correct,
      (SELECT count(*) FROM public.audio_recordings r
        WHERE r.assessment_id = a.id AND r.deleted_at IS NULL) AS recordings,
      (SELECT count(*) FROM public.handwriting_photos h
        WHERE h.assessment_id = a.id) AS photos,
      a.created_at::timestamptz(0) AS started,
      a.completed_at::timestamptz(0) AS finished
    FROM public.assessments a
      JOIN public.child_profiles c ON c.id = a.child_id
      LEFT JOIN public.users u ON u.id = a.user_id
    ORDER BY a.id DESC''',
  'answers': '''
    SELECT r.assessment_id, c.participant_code AS child,
      CASE r.activity_key WHEN 'ran' THEN 'rapid naming'
        ELSE r.activity_key END AS module,
      r.item_id AS question, r.response AS answer,
      replace(r.mark, '_', ' ') AS mark,
      round(r.duration_ms / 1000.0, 1) AS seconds, r.remarks,
      r.updated_at::timestamptz(0) AS saved
    FROM public.item_responses r
      JOIN public.assessments a ON a.id = r.assessment_id
      JOIN public.child_profiles c ON c.id = a.child_id
    ORDER BY r.assessment_id DESC, r.activity_key, r.item_id''',
  'recordings': '''
    SELECT r.assessment_id, c.participant_code AS child,
      CASE r.activity_key WHEN 'ran' THEN 'rapid naming'
        ELSE r.activity_key END AS module,
      round(r.duration_ms / 1000.0, 1) AS seconds,
      (SELECT string_agg(w ->> 'word', ' ')
        FROM json_array_elements(r.transcript::json) w) AS words_heard,
      r.deleted_at IS NOT NULL AS audio_deleted, r.file_path AS file,
      r.created_at::timestamptz(0) AS recorded
    FROM public.audio_recordings r
      JOIN public.assessments a ON a.id = r.assessment_id
      JOIN public.child_profiles c ON c.id = a.child_id
    ORDER BY r.assessment_id DESC, r.activity_key''',
  'photos': '''
    SELECT h.assessment_id, c.participant_code AS child, h.item_id AS task,
      round(h.size_bytes / 1024.0) AS size_kb,
      h.updated_at::timestamptz(0) AS saved
    FROM public.handwriting_photos h
      JOIN public.assessments a ON a.id = h.assessment_id
      JOIN public.child_profiles c ON c.id = a.child_id
    ORDER BY h.assessment_id DESC, h.item_id''',
  'adaptive_tests': '''
    SELECT t.id AS test_id, c.participant_code AS child, u.email AS done_by,
      CASE WHEN t.training THEN 'training' ELSE 'test' END AS kind,
      t.skill, t.start_level, t.end_level,
      (SELECT count(*) FROM json_array_elements(t.answers::json) x
        WHERE (x ->> 'correct')::boolean) AS correct,
      json_array_length(t.answers::json) AS questions,
      t.created_at::timestamptz(0) AS done
    FROM public.adaptive_tests t
      JOIN public.child_profiles c ON c.id = t.child_id
      JOIN public.users u ON u.id = t.user_id
    ORDER BY t.id DESC''',
};

/// The statements that (re)build the views, in order.
Iterable<String> get overviewStatements sync* {
  yield 'CREATE SCHEMA IF NOT EXISTS overview';
  for (final MapEntry(key: name, value: query) in overviewViews.entries) {
    yield 'DROP VIEW IF EXISTS overview.$name';
    yield 'CREATE VIEW overview.$name AS $query';
  }
}
