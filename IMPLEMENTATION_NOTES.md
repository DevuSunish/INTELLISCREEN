# INTELLISCREEN: implementation notes

Handoff guide for the screening-model work: [docs/MULTIMODAL_INTEGRATION.md](docs/MULTIMODAL_INTEGRATION.md).

## Running

Backend (from `backend/`):

```bash
python -m pip install -r requirements.txt
python -m uvicorn app.main:app --reload
```

Startup creates missing tables, upgrades older databases in place (adds columns,
never drops data) and seeds the four demo profiles if they are missing.

Settings can be put in `backend/.env` (git-ignored; copy `backend/.env.example`).
Real environment variables take precedence.

| Variable | Default | Purpose |
| --- | --- | --- |
| `DATABASE_URL` | unset → falls back to `INTELLISCREEN_DATABASE_URL`, then `sqlite:///<backend>/intelliscreen.db` | PostgreSQL connection string (e.g. Neon). `postgres://` / `postgresql://` URLs are used with the psycopg driver automatically. The SQLite fallback is temporary. |
| `INTELLISCREEN_TOKEN_SECRET` | random value generated once into `backend/.intelliscreen_secret` (git-ignored) | Token signing secret. Set it explicitly in any shared deployment. |
| `INTELLISCREEN_RECORDINGS_DIR` | `backend/recordings/` (git-ignored) | Where WAV recordings are stored on this machine. The database stores their path, size and duration. |
| `INTELLISCREEN_ACCESS_TOKEN_EXPIRE_MINUTES` | `720` | Token lifetime. |
| `INTELLISCREEN_SCREENING_ADAPTER` | unset | `package.module:factory` of the screening model adapter. Unset: no model, screening requests return 503. |
| `TEST_DATABASE_URL` | unset → in-memory SQLite | Tests only: a separate, empty PostgreSQL database. The tests drop all its tables. |

### PostgreSQL with Neon

1. Sign in at <https://console.neon.tech> and create a project (any region close
   to you; PostgreSQL 16 or 17). Neon creates a database (`neondb`) and a role.
2. On the project dashboard click **Connect**, choose the branch/database/role and
   copy the connection string. It looks like
   `postgresql://<role>:<password>@ep-xxxx.<region>.aws.neon.tech/neondb?sslmode=require&channel_binding=require`.
   Either the pooled (`-pooler`) or the direct host works.
3. `cp backend/.env.example backend/.env` and set `DATABASE_URL=` to that string
   (and a `INTELLISCREEN_TOKEN_SECRET`). Never commit `.env`.
4. Start the backend. The first start creates all tables in Neon and seeds the
   four demo profiles. `GET /api/v1/health` returns ok; the Neon console's
   *Tables* view shows the tables.
5. Optional, for running the tests against PostgreSQL: create a second Neon
   database (e.g. `intelliscreen_test`, under *Databases*) and set
   `TEST_DATABASE_URL` to its connection string. Never point it at the real
   database: the tests drop every table.

A local PostgreSQL works the same way, e.g.
`DATABASE_URL=postgresql://intelliscreen:<password>@localhost:5432/intelliscreen`
after `sudo -u postgres createuser -P intelliscreen` and
`sudo -u postgres createdb -O intelliscreen intelliscreen`.

### Moving the SQLite data

The old SQLite file is not deleted or modified. A copy was saved as
`backend/intelliscreen.backup-2026-10-27.db`. When the switch was made it only held
child profiles (four demo profiles and `bineta_boy`; no users or assessments).
The demo profiles are re-seeded automatically. To copy the others, register your
account in the app (against PostgreSQL), then from `backend/`:

```bash
python -m app.db.copy_sqlite_profiles --owner-email you@example.com
```

Profiles without an owner are hidden by the API, so `--owner-email` assigns the
copied profiles to that account. Running it again skips profiles already copied.

Frontend (from `frontend/`): `flutter run -d linux`. The API defaults to
`http://127.0.0.1:8000/api/v1` (Linux desktop/web) and `http://10.0.2.2:8000/api/v1`
on the Android emulator. Override with
`--dart-define=INTELLISCREEN_API_URL=http://<host>:8000/api/v1`.

## API

Public: `GET /api/v1/health`, `POST /auth/register`, `POST /auth/login`.
Everything else requires `Authorization: Bearer <token>`.

| Endpoint | Purpose |
| --- | --- |
| `GET /auth/me` | Current account |
| `GET /children/`, `GET /children/{id}` | Profiles visible to the account |
| `POST /children/` | Create a profile owned by the account: participant code, age, gender, grade (Add Child screen) |
| `POST /assessments/` | Start a Session 1 assessment for `{"child_id", "age_group"}` (`5-7`, `8-10`, `11-13`, `14-15`, chosen by the assessor); returns the open one (200) if the account already has one in progress for that child and age group, 409 if the open one is for another age group, otherwise creates it (201) |
| `GET /assessments/{id}/content` | Questions, passages and stimuli of the assessment's age group (`backend/app/assessment_content.py`, from Protocol v2.1) |
| `GET /assessments/{id}/responses` | Saved item responses |
| `PUT /assessments/{id}/responses/{item_id}` | Save one item (idempotent). Multiple choice: `{"response": "<option>"}`, marked automatically, or `{"mark": "not_attempted"}`. Open items: `{"mark": "correct" \| "incorrect" \| "not_attempted"}`. Timed items (`HW_*_COPY`, `HW_*_DICT`, `RAN_*`): `{"duration_ms": n}`. Optional `remarks`. |
| `GET /assessments/{id}/recordings` | Saved recordings (metadata) |
| `PUT /assessments/{id}/recordings/{key}` | Multipart WAV upload (`file`) for `reading`, `ran` or `memory`; replaces an earlier one |
| `GET /assessments/?child_id=&status=` | The account's assessments |
| `GET /assessments/{id}` | One assessment with its activity statuses |
| `PATCH /assessments/{id}/status` | `{"status": "completed" \| "cancelled"}` |
| `GET /assessments/{id}/activities` | Activity statuses |
| `PUT /assessments/{id}/activities/{key}` | `{"status": ...}`; creates or updates (idempotent) |
| `POST /assessments/{id}/screening` | Run the configured screening model for a completed assessment and save its output |
| `POST /results/`, `GET /results/`, `GET /results/{id}` | Store model output produced elsewhere / read saved results |
| `GET /progress/{child_id}` | Counts and full history (activities, result) for the account |

### Status vocabulary

- Assessment: `in_progress` → `completed` or `cancelled` (both final). "Not started"
  means no assessment exists. Completing requires every module completed or skipped.
  Repeating the current status is accepted so retries are harmless.
- Activity (module) keys: `handwriting`, `reading`, `phonological`, `ran`, `memory`.
  Status: `not_started`, `in_progress`, `completed`, `skipped`. Saving data moves a
  module to `in_progress`. A module can only be `completed` when its data is there:
  handwriting – both timers; reading, memory – recording; phonological – every item
  marked (not attempted allowed); RAN – timer and recording. A skipped module
  rejects new data until it is set back to `in_progress`. One row per assessment
  and module (unique constraint). Read-only once the assessment is finished.
- No totals, accuracy or scores are computed (Protocol v2.1 rule 1). Marks are
  stored as given: correct / incorrect / not_attempted.
- Results: one per assessment, only for completed assessments; `model_version`
  and `result_category` required, scores within 0–1.

### Authorization rules

- The four demo profiles (`demo-1`…`demo-4`, no owner) are shared: every signed-in
  account can see them and run assessments for them.
- Other profiles are visible only to their owner. Older profiles without an owner
  that are not demo profiles (for example ones created with the removed Add Child
  screen) stay in the database but are not exposed by the API.
- Assessments, activity statuses and results belong to the account that started the
  assessment. Other accounts get 404 and do not see them in lists or progress. Each
  account therefore has its own history for the shared demo profiles.
- Assessments created before this change have no owner and are not exposed.

## Frontend

- Sign-in and registration use the backend; the dashboard opens only after a real
  token is returned. Closing the dashboard (Sign Out or back) clears the token. Any
  401 from a protected endpoint ends the session and returns to sign-in.
- The token is held in memory only. Secure storage on Linux needs libsecret, which
  is not installed or used, so users sign in again after restarting the app. Saved
  data is unaffected.
- Child Profiles shows the profiles returned by `GET /children/` and uses their
  database ids. Names, grade, gender, date of birth and notes of the four demo
  children are presentation-only defaults keyed by participant code; age and
  registration date come from the backend.
- The profile screen's history, status and counts, and the dashboard statistics, come
  from `GET /progress/{id}`. There is no hardcoded history.
- Child Profiles has an **Add Child** button: participant code, age, grade and
  gender only (no names).
- The assessment workflow asks for the age group when starting, shows that age
  group's Session 1 questions in each module, and saves every answer, mark,
  remark, timing and recording as it happens. Reopening resumes the in-progress
  assessment with everything saved so far. Each module can be completed (when its
  data is recorded) or skipped. Saved assessments open read-only from the
  profile's history ("View saved responses").
- Audio (reading, RAN, memory) is recorded with ALSA `arecord` (Linux only, package
  `alsa-utils`) as 16 kHz mono WAV and uploaded to the backend, which stores it in
  `backend/recordings/<code>/assessment_<id>_S01_ages-<group>_<date>/<code>_S01_<module>.wav`
  (`<code>` = the child's participant code, made filename-safe). Re-recording replaces
  the file; one recorded under the earlier `assessment_<id>/` layout is moved. Android/iOS/Windows recording
  is not implemented yet. No audio processing is done.

## Screening model

No screening model is integrated. Completing an assessment records the completed
activities only; it never starts inference or creates a result. The adapter
interface (`backend/app/screening/`), the inference lifecycle (`inference_status`)
and the result endpoints are ready for real model output; see the handoff guide.

## Tests

- Backend: `cd backend && python -m pytest` (in-memory SQLite; never touches
  `intelliscreen.db` or the PostgreSQL database in `.env`). Against PostgreSQL:
  `TEST_DATABASE_URL=postgresql://... python -m pytest` with a separate, empty
  database (all its tables are dropped).
- Frontend: `cd frontend && flutter analyze && flutter test` (HTTP is mocked).
- UI end-to-end on Linux against a running backend (registers the given account):

  ```bash
  flutter test integration_test/app_flow_test.dart -d linux \
    --dart-define=INTELLISCREEN_API_URL=http://127.0.0.1:8000/api/v1 \
    --dart-define=E2E_EMAIL=someone@example.com --dart-define=E2E_PHASE=assess
  # then the same command with E2E_PHASE=verify (a fresh app process)
  ```
