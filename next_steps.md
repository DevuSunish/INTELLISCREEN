# INTELLISCREEN: next steps

The project's to-do list. Keep it up to date: tick items off when they are
done, add new ones as they come up. Newest decisions go in **Decisions**.

_Last updated: 2026-12-10_

---

## 👉 Where we are

**For now: the server runs on your laptop.** Tablets on the same Wi-Fi send
answers and recordings to the laptop; recordings are saved in
`backend\recordings` for feature extraction. No online accounts needed.

- [x] Work saved to GitHub (branch `feature/assessment-postgresql`).

### Later: putting the server online (Render + Cloudflare), decided to do later
Only needed if tablets must send data from schools while far from the laptop.
Everything is ready in the code (`render.yaml`, `backend/Dockerfile`, R2 storage).
- [ ] Render account → New → Blueprint → this repo, branch `feature/assessment-postgresql`; fill in `DATABASE_URL` (from `backend\.env`, never paste it in chat).
- [ ] Cloudflare R2: bucket `intelliscreen-recordings` + API token; put the four `R2_` values in Render. ⚠️ Without R2, recordings on free Render are lost within ~15 minutes: never record real children before this is done.
- [ ] Send Claude the Render address; Claude makes it the app's default.

## 🧑 You need to do

- [x] Turn on Developer Mode
- [x] Unblock Flutter in Smart App Control
- [x] Android command-line tools and licences
- [x] Contact email: intelliscreen67@gmail.com
- [x] Card on file for Cloudflare R2: OK
- [ ] **Add `C:\Users\user\flutter\bin` to PATH** so `flutter` and `dart` work in any terminal.
- [ ] **Tell Claude when the model is good**, so recordings are deleted automatically.

## ✅ Done

- [x] Server rewritten in Dart, with the same features as the Python one. Python is kept as a backup.
- [x] App records voice on Android tablets and phones.
- [x] App ID `com.intelliscreen.app`; app name "INTELLISCREEN".
- [x] Stays signed in for 7 days (both servers).
- [x] Delete-recordings command: `dart run bin/recordings.dart mark-extracted <ids>`, then `purge` (lists only) or `purge --yes` (deletes). Automatic mode with `INTELLISCREEN_AUTO_DELETE_RECORDINGS=true` (off for now).
- [x] Recordings can be stored in Cloudflare R2 (used automatically when `R2_*` is set) or in the local folder.
- [x] Deploy files: `backend/Dockerfile`, `backend/.dockerignore`, `render.yaml` (free plan, Singapore).
- [x] App waits 60 s for the server (a free Render server takes up to a minute to wake).
- [x] Tests: 59 backend and 35 app tests pass.
- [x] HOW_TO_RUN.md: Dart server, Android, delete command, going online, Linux needs `libsecret-1-dev`.

## 🔨 To do (Claude)

### After the server is online
- [ ] Make the Render address the app's default; remove plain-HTTP access (`usesCleartextTraffic`).
- [ ] Watch the first Render deploy (the Docker image was never built locally).
- [ ] Decide: move the Neon database from the US to Singapore, so data stays closer.

### Privacy and consent
- [ ] Child profile: "Parent/guardian consented to audio recording" with date. Asked on Add Child, and can be added later on the profile.
- [ ] Server refuses recordings for a child without consent. Demo profiles are exempt.
- [ ] App explains when consent is missing.
- [ ] Privacy policy (file + screen in the app): only participant codes, no names; what is recorded; where it is stored; recordings deleted once features are extracted; contact intelliscreen67@gmail.com.
- [ ] Withdrawal: delete one child's data and recordings on request.

### Offline use (schools without internet)
- [ ] Phase 1: saves made without internet wait on the tablet and upload later. Show "N changes waiting to upload".
- [ ] Phase 2: start assessments and add children offline (backend change needed).

### Smaller items
- [ ] Flutter 3.50 deprecates `package:flutter/material.dart` → move to `material_ui` (notes only, not errors).
- [ ] Retire the Python backend after a real session runs fine on the Dart server.

## 📌 Decisions

- 2026-12-10: Backend moves to Dart; Python is kept as a backup for now.
- 2026-12-10: Target devices: Android tablets and phones.
- 2026-12-10: App ID `com.intelliscreen.app`.
- 2026-12-10: Hosting must be free → Render (server) + Cloudflare R2 (recordings) + Neon (database).
- 2026-12-10: Render + Cloudflare postponed; for now the server runs on the laptop and recordings are saved there.
- 2026-12-10: Offline saving: yes. Stay signed in: yes, 7 days.
- 2026-12-10: Parents consent to recordings; children are identified only by codes; contact intelliscreen67@gmail.com.
- 2026-12-10: Recordings are deleted after features are extracted: on command for now, automatically once the model is good.
