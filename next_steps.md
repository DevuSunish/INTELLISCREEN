# INTELLISCREEN: next steps

The project's to-do list. Keep it up to date: tick items off when they are
done, add new ones as they come up. Newest decisions go in **Decisions**.

_Last updated: 2026-12-10_

---

## 🧑 You need to do (on this Windows PC)

- [x] **Turn on Developer Mode**: Settings → System → For developers. Flutter cannot build Android apps on Windows without it.
- [x] **Unblock Flutter in Smart App Control**: Windows Security → App & browser control. It blocks `flutter test` (impellerc.exe), so the app's tests can't run.
- [x] Android command-line tools and licences (done; `flutter doctor` shows the Android toolchain OK)
- [ ] **Add `C:\Users\user\flutter\bin` to PATH** so `flutter` and `dart` work in any terminal.
- [ ] **Give the contact email** for the privacy policy and consent text.
- [ ] **Give the study end date** (recordings are deleted after it).
- [ ] **Run the Dart server against Neon once** (`cd backend && dart run bin/server.dart`) and do one test screening.

## ✅ Done

- [x] Dart backend has everything the Python backend has (age groups, skipped modules, Session 1 content, answers, WAV uploads, sign-up fields). 49 tests pass, and the WAV reader matches Python on all 15 real recordings.
- [x] Session 1 questions are generated from the Python file, and a test checks they are identical.
- [x] App records audio on Android, iOS and Windows (`record` plugin); Linux still uses `arecord`.
- [x] Android: microphone and internet permissions, plain-HTTP access to the laptop, app name "INTELLISCREEN".
- [x] App ID is now `com.intelliscreen.app` (Android, iOS, macOS, Linux).
- [x] Stays signed in: the session is kept in secure storage (Android Keystore) until the token expires or you sign out. The Android back button on the dashboard no longer signs out.
- [x] HOW_TO_RUN.md: sections for the Dart backend and for Android tablets.

## 🔨 To do (Claude)

### Privacy and consent (parents must consent to recordings)
- [ ] Child profile: "Parent/guardian consented to audio recording" with date. Ask for it on Add Child, and allow recording it later on the profile.
- [ ] Server refuses recording uploads for a child without consent (Dart and Python backends). Demo profiles are exempt.
- [ ] App: the recording button explains that consent is missing instead of failing.
- [ ] Privacy policy (`PRIVACY_POLICY.md` plus a screen in the app): only participant codes, no names; what is recorded; where it is stored; kept until the study ends; how to contact you and withdraw. The email is left blank until you give it.
- [ ] Withdrawal: delete one child's recordings and data on request.

### Recordings kept "until the study ends"
- [ ] Command `dart run bin/purge_recordings.dart`: lists what would be deleted, then deletes recordings after the study end date only when confirmed. It's a command rather than a timer, so a wrong date can't silently delete research data.

### Hosting (recommended: Fly.io, Mumbai region, disk volume for recordings)
- [ ] Dockerfile + `fly.toml` for the Dart server, with HTTPS.
- [ ] Decide: move the Neon database from the US to an Asian region (Singapore) so data stays closer.
- [ ] Deploy (needs your Fly.io account; Claude will ask before deploying).
- [ ] App's default server address → the hosted HTTPS URL; remove `usesCleartextTraffic`.
- [ ] Backups of the recordings volume.

### Offline use (schools without internet)
- [ ] Phase 1: when saving fails for lack of connection, answers, timings, module statuses and recordings go into a queue on the tablet and upload automatically later. Show "N changes waiting to upload".
- [ ] Phase 2: start a new assessment and add children offline. This needs content cached on the tablet and IDs created on the tablet (a backend change).
- Waiting on: Smart App Control unblocked, so this can be tested properly.

### Smaller items
- [ ] Linux build now needs `sudo apt install libsecret-1-dev` (secure storage). Add to HOW_TO_RUN.md.
- [ ] Token lifetime is 12 hours, so "stay signed in" lasts one working day. Decide whether to make it longer (e.g. 7 days).
- [ ] Flutter 3.50 deprecates `package:flutter/material.dart` → move to `material_ui` (13 notes, not errors).
- [ ] Retire the Python backend after a real session runs fine on the Dart server.
- [ ] Commit the work (nothing committed yet).

## 📌 Decisions

- 2026-12-10: Backend moves to Dart; Python is kept as a fallback for now. Every API change goes into both.
- 2026-12-10: Target devices are Android tablets and phones.
- 2026-12-10: App ID `com.intelliscreen.app`.
- 2026-12-10: Hosted server with HTTPS: yes (Fly.io recommended).
- 2026-12-10: Offline saving: yes.
- 2026-12-10: Stay signed in: yes.
- 2026-12-10: Recordings are kept until the study ends; parents consent to recordings; children are identified only by codes; parents contact the team by email.
