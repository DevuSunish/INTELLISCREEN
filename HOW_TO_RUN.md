# 🚀 INTELLISCREEN — How to Run

Two terminals: **backend first**, then the **app**.

The database is **Neon PostgreSQL** (project `jolly-hill-53542514`, database `neondb`),
already configured in `backend/.env`. Audio recordings are saved on this laptop in
`backend/recordings/<participant code>/` (see *Where the data is* below).

---

## 🖥️ Terminal 1 — Backend (FastAPI + Neon)

```bash
cd /home/user/Documents/dyslexia_project/INTELLISCREEN/backend
source .venv/bin/activate
uvicorn app.main:app --reload --port 8000
```

Wait for `Application startup complete.` Then check http://localhost:8000/api/v1/health.
It should show `{"status":"ok"}`.

⏳ Neon is in the US and sleeps when idle, so startup can take **up to ~1 minute**
and each request a few seconds. For a demo, start the backend a few minutes early.

📄 API docs: http://localhost:8000/docs

---

## 📱 Terminal 2 — App (Flutter, Linux desktop)

```bash
cd /home/user/Documents/dyslexia_project/INTELLISCREEN/frontend
flutter run -d linux
```

> 🎙️ Audio recording works on **Linux desktop only** (it uses `arecord`).
> Do not use `-d chrome`. Check the microphone first:
> `arecord -d 3 test.wav && aplay test.wav`

---

## 🧭 Using the app — step by step

### 1. Sign in

**First time: create an account**
1. On the sign-in screen tap **New here? Create an account**.
2. Fill in the **Create Account** page:
   - **I am a**: **Parent**, **Teacher** or **Assessor**
   - **Full Name** (required)
   - **Email Address** (required; used to sign in)
   - **Phone Number** (optional)
   - **Password** (at least 8 characters) and **Confirm Password**
3. Tap **Create Account**. You are signed in and the **Screening Dashboard** opens with
   *"Welcome back, <your name>!"*.
   If it says *"An account with this email already exists"*, go back and **Sign In** instead.

**Every time after that: sign in**
1. Enter your **email** and **password**.
2. Tap **Sign In**. Your role comes from your account.
3. A wrong email or password shows *"Invalid email or password"*.

Accounts created before the Create Account page existed still sign in normally.
They have no name stored, so the dashboard greets them by role.

Good to know:
- You must sign in again **every time the app is started**. The login is not stored on the laptop.
- A login lasts 12 hours. After that the app returns to the sign-in screen with
  *"Your session has expired"*. Sign in again; nothing is lost.
- Each account sees **its own** children and assessments. The 4 demo children are visible
  to every account, but each account has its own assessments for them.
- **Sign Out** (top right of the dashboard) ends the session.

### 2. Choose or add a child

1. Dashboard → **Child Profiles** (or **New Assessment**; both open the list).
2. Tap a child, **or** tap **Add Child** (bottom right) and enter:
   **Participant Code** (e.g. `P-001`, not the child's name), **Age**, **Grade of Study**, **Gender** → **Save Profile**.
   The new child appears in the list.

### 3. Start the assessment

1. On the child's profile tap **Start New Assessment**.
2. Tap **Start Assessment** and choose the **age group**: 5–7, 8–10, 11–13 or 14–15.
   You choose it; it is not taken from the child's age.
3. The 5 modules are listed. Do them in any order. Tap one to open it.

If an assessment is already in progress for this child, it **opens where you left off**.
Finish it, or cancel it (✕ at the top right), before starting another.

### 4. Do each module

Blue boxes are what **you say**; yellow boxes are what the **child sees**.

| Module | What to do |
|---|---|
| **Handwriting** | Read the intro. **Copying:** child copies the sentence on paper → **Start Timer** … **Stop & Save**. **Dictation:** read the sentence aloud (repeat as needed) → **Start Timer** … **Stop & Save**. Keep the paper; photograph it separately. |
| **Reading** | Read the instruction → **Start Recording** → child reads the passage aloud → **Stop & Save**. |
| **Phonological Awareness** | Ask each question. Multiple choice: tap the option the child chose (it is marked automatically). Other questions: tap **Correct / Incorrect / Not attempted**. Remarks are optional (**Save remarks**). **Every** item must be marked. |
| **RAN** | Read the instruction, say *"Ready? Go."* and tap **Start (Timer + Recording)** at the same moment → child names the items → **Stop & Save**. |
| **Memory** | **Start Recording** → read every trial in order (no stop rule) → **Stop & Save** after the last one. |

Wait for **"Saved time"** / **"Saved recording"** under the button, or **"All answers saved"**
in Phonological, before leaving a module.

Then, at the bottom of the module:
- **Mark Module Completed**. If something is missing, it says what (e.g. *"Missing: audio recording"*).
- **Skip Module** if it is not given. It is saved as *Skipped*. **Resume Module** undoes it.

Recording again (**Start** on a module that already has a recording) asks **Replace?** and
replaces the earlier recording.

### 5. Finish

1. When all 5 modules show **Completed** or **Skipped**, tap **Complete & Save Screening Session**.
2. Back on the child's profile, the session shows as **Completed**.
3. Tap **View saved responses** to see the marks, remarks, times and recordings.

The app computes **no scores** and makes **no diagnosis**. It only stores the raw data.

### Where the data is

- Answers, marks, times and statuses → the **Neon** database.
- Audio → this laptop, one folder per child (participant code), one sub-folder per assessment:
  ```
  backend/recordings/
  └── P-001/
      └── assessment_12_S01_ages-8-10_2026-10-27/
          ├── P-001_S01_reading.wav
          ├── P-001_S01_ran.wav
          └── P-001_S01_memory.wav
  ```

---

## 🛠️ First-time setup (new laptop only)

Already done on this laptop. You only need this on a fresh machine.

> ⚠️ **Do not run `cp .env.example .env` on this laptop.** It overwrites your Neon
> connection string with the placeholder `HOST`, and the backend fails with
> `failed to resolve host 'HOST'`.

```bash
# Backend
cd INTELLISCREEN/backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
# Edit .env:
#   DATABASE_URL=<Neon connection string, from console.neon.tech → Connect>
#   INTELLISCREEN_TOKEN_SECRET=<any long random string>

# App
cd ../frontend
flutter pub get
sudo apt install alsa-utils     # arecord, usually already installed
```

No `DATABASE_URL` in `.env`? The backend falls back to the local SQLite file
`backend/intelliscreen.db` (temporary). Never commit `.env`. It is git-ignored.

---

## 🧪 Tests (optional)

```bash
# Backend (in-memory SQLite, does not touch Neon)
cd /home/user/Documents/dyslexia_project/INTELLISCREEN/backend
source .venv/bin/activate
pytest tests/ -v

# Frontend
cd /home/user/Documents/dyslexia_project/INTELLISCREEN/frontend
flutter analyze
flutter test
```

To test against PostgreSQL, use a **separate, empty** database, because the tests
drop all its tables. Never use the real `neondb`:
`TEST_DATABASE_URL='postgresql://...' pytest tests/ -v`

---

## 📦 Optional — copy old SQLite profiles to Neon

Register your account in the app first. Then:

```bash
cd /home/user/Documents/dyslexia_project/INTELLISCREEN/backend
source .venv/bin/activate
python -m app.db.copy_sqlite_profiles --owner-email you@example.com
```

The SQLite file is only read, never changed. A backup is at `backend/intelliscreen.backup-2026-10-27.db`.

---

## ❗ Troubleshooting

| Problem | Fix |
|---|---|
| App says **"Cannot reach the INTELLISCREEN server"** | Terminal 1 is not running, still starting, or not on port 8000 |
| Backend stuck at `Waiting for application startup.` | Neon is waking up; wait up to a minute. Check internet. |
| `Address already in use` on port 8000 | Another backend is running: `pkill -f "uvicorn app.main:app"`, then start again |
| **"Could not start the microphone"** | Install `alsa-utils`, plug in / allow the mic, test with `arecord -d 3 test.wav` |
| `ModuleNotFoundError` in backend | Run `source .venv/bin/activate` first, then `pip install -r requirements.txt` |

---

## 📋 Quick reference

| Terminal | What | Command |
|---|---|---|
| 1 | Backend | `cd backend && source .venv/bin/activate && uvicorn app.main:app --reload --port 8000` |
| 2 | App | `cd frontend && flutter run -d linux` |
| 3 | Tests | `pytest tests/ -v` · `flutter test` |
