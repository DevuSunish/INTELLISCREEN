# 🚀 INTELLISCREEN — How to Run

Two terminals: **backend first**, then the **app**.

The database is **Neon PostgreSQL** (project `jolly-hill-53542514`, database `neondb`),
already configured in `backend/.env`. Audio recordings are saved on this laptop in
`backend/recordings/`.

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

### 🎯 Or: the Dart backend (same API, same Neon database)

The backend is also written in Dart (`backend/bin`, `backend/lib`). It serves the
same API, so the app works with either one. Run **one** of them, not both, on port 8000.

```bash
cd INTELLISCREEN/backend
dart pub get          # first time only
dart run bin/server.dart
```

It reads the same `backend/.env` (`DATABASE_URL`, `INTELLISCREEN_TOKEN_SECRET`) and
saves recordings in `backend/recordings/`. Start it **from the `backend` folder**,
because those paths are relative to the current folder.
Unlike the Python backend, it needs `DATABASE_URL`. There is no SQLite fallback.

Tests (in-memory, never touch Neon): `dart test`

### 🗑️ Deleting recordings after feature extraction

```bash
cd INTELLISCREEN/backend
dart run bin/recordings.dart mark-extracted 12 13 14   # features of these assessments are extracted
dart run bin/recordings.dart purge                     # list what would be deleted (deletes nothing)
dart run bin/recordings.dart purge --yes               # delete those WAV files
```

Only completed assessments can be marked. The database keeps a record that each
recording existed. Once the model is trusted, set
`INTELLISCREEN_AUTO_DELETE_RECORDINGS=true` in `.env`: marking an assessment
then deletes its recordings immediately.

The Linux app build now needs `sudo apt install libsecret-1-dev` (to stay signed in).

---

## 🔐 Sign in with Google (optional)

The button appears only on Android, and only when the app is built with a client ID.

1. In console.cloud.google.com create a project, then set up **Google Auth Platform**
   (app name INTELLISCREEN, audience External, add your own email as a test user).
2. Create an OAuth client of type **Android**: package `com.intelliscreen.app`, and the SHA-1 of the
   signing key. Each computer that builds the app has its own debug key:
   `keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android`
3. Create a second OAuth client of type **Web application**. Copy its client ID.
4. Add `GOOGLE_CLIENT_ID=<web client ID>` to `backend/.env` and restart the Dart server.
5. Build the app with `--dart-define=GOOGLE_SERVER_CLIENT_ID=<web client ID>`.

An email that already has a password account must keep signing in with the password.

---

## ☁️ Putting the server online (free: Render + Cloudflare R2 + Neon)

Render runs the Dart server with HTTPS, R2 stores the recordings (Render has no
disk) and Neon stays the database. All three free plans.

**1. Cloudflare R2 (recordings)**
1. dash.cloudflare.com → R2 → enable it (it may ask for a card; nothing is charged under 10 GB).
2. Create bucket `intelliscreen-recordings`. Location hint: Asia-Pacific.
3. R2 → Manage API tokens → Create token, permission **Object Read & Write**, only this bucket.
   Note the **Access Key ID**, **Secret Access Key** and your **Account ID**.

**2. Push the code to GitHub.** Render deploys from the repository, and the Dart backend must be committed and pushed first.

**3. Render (server)**
1. render.com → sign up with GitHub (no card needed).
2. New → **Blueprint** → pick this repository. It reads `render.yaml`.
3. Fill in `DATABASE_URL` (Neon), `R2_ACCOUNT_ID`, `R2_BUCKET`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`.
4. Wait for the deploy, then open `https://<your-service>.onrender.com/api/v1/health`.
   It should show `{"status":"ok",...}`.

**4. Point the app at it**

```bash
flutter run --dart-define=INTELLISCREEN_API_URL=https://<your-service>.onrender.com/api/v1
```

Good to know:
- The free server **sleeps after 15 minutes** without use; the first request then takes up to a minute (the app waits 60 s).
- Feature extraction reads the WAV files from the R2 bucket (Cloudflare dashboard, `rclone`, or any S3 tool).
- To delete recordings after extraction against the online setup, run `bin/recordings.dart` on the laptop with the same
  `DATABASE_URL` and `R2_*` values in `backend/.env`. It then deletes from R2.

---

## 📱 Android tablet or phone

The tablet talks to the backend on the laptop over Wi-Fi, so both must be on the same network.

1. Find the laptop's IP address (Windows: `ipconfig`, Linux: `hostname -I`), e.g. `192.168.1.20`.
2. Allow port 8000 through the laptop's firewall.
3. Start the backend as above. The Dart server listens on all network interfaces.
   The Python one needs `--host 0.0.0.0`.
4. Plug in the tablet with USB debugging on, then:

```bash
cd INTELLISCREEN/frontend
flutter run --dart-define=INTELLISCREEN_API_URL=http://192.168.1.20:8000/api/v1
```

The first recording asks for microphone permission. On the Android emulator the
default address `10.0.2.2` already points at the laptop, so the `--dart-define` is not needed there.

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

## 🧭 Demo flow

1. **Create an account** (first time) or **sign in**.
2. **Child Profiles** → pick a child, or **Add Child** (participant code, age, grade, gender).
3. **New Assessment** → **Start Assessment** → choose the **age group** (5–7, 8–10, 11–13, 14–15).
4. Open each module:
   - **Handwriting:** Start Timer → Stop & Save, for copying and for dictation.
   - **Reading:** Start Recording → child reads → Stop & Save.
   - **Phonological Awareness:** tap the child's option (auto-marked) or Correct / Incorrect / Not attempted. Remarks are optional. Every item must be marked.
   - **RAN:** say "Ready? Go." → Start (timer + recording) → Stop & Save.
   - **Memory:** Start Recording → read all trials → Stop & Save.
   - Then **Mark Module Completed**, or **Skip Module**.
5. All 5 modules completed or skipped → **Complete & Save Screening Session**.
6. Child profile → **View saved responses** shows what was saved.

Closing and reopening the app resumes the in-progress assessment.

---

## 🛠️ First-time setup (new laptop only)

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
