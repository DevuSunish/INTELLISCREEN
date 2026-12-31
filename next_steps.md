# INTELLISCREEN: next steps

The project's to-do list. Keep it up to date: tick items off when they are
done, add new ones as they come up. Newest decisions go in **Decisions**.

_Last updated: 2026-12-31_

---

## 🔁 GitHub steps (after every round of changes)

Claude reminds you at the end of each round. The cycle: **my fork → Devu's repo → merge → pull back**.

1. **Claude** commits, pushes to your fork (`origin`) and opens a pull request into Devu's repo (`gh pr create`).
2. **You:** open the pull request link Claude gives you and click **Merge pull request**.
3. **You:** pull the merged code back:
   ```powershell
   cd C:\Users\user\Documents\dyslexia_project\INTELLISCREEN
   git checkout main
   git pull upstream main
   git push origin main
   ```
4. **Tell Claude** "pulled". Claude checks everything matches and starts the next branch from `main`.

Remotes: `origin` = binetasaju/INTELLISCREEN (your fork), `upstream` = DevuSunish/INTELLISCREEN.
GitHub CLI is at `C:\Users\user\Desktop\GitHubCLI\bin\gh.exe` (portable; add its `bin` folder to PATH to type `gh`).
Current working branch: `feature/faster-sign-in`.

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
- [ ] **Merge each pull request and pull `main` back** (see GitHub steps above). Claude reminds you every round.
- [x] **Add `C:\Users\user\flutter\bin` to PATH** so `flutter` and `dart` work in any terminal.
- [x] **Start the Dart server once** (see HOW_TO_RUN.md): it adds the new consent column to the Neon database by itself.
- [ ] **Test on a tablet**: add a child with consent, record, then try airplane mode mid-session. Tell Claude what breaks.
- [x] **Set up Google sign-in** (done, tried on the phone).
- [x] **Speech to text:** Deepgram key is in `backend\.env` (2026-12-30); checked with a computer-made voice.
- [ ] Try speech to text on the phone with your own voice, then check the words in the finished assessment.
- [x] **Children's voices and Deepgram:** confirmed as okay by the project owner (2026-12-30). Each child still needs the parent's speech-to-text consent in the app.
- [ ] **Tell Claude when the model is good**, so recordings are deleted automatically.

## ✅ Done

**2026-12-31: Progress shows reports; adaptive tests wait for their questions**
- [x] Progress: View full report opens it in the app; each screening under "Previous reports" has its own report. Levels and training will show here too.
- [x] The Adaptive tab is for new tests and training. Both are built but switched off: the tab says "Coming soon".
- [ ] **Waiting for the user:** the questions and the training methods. Then replace the sample questions in `backend/lib/src/core/adaptive_content.dart`, adapt the training pages, and set `adaptiveReady` to true in `frontend/lib/models/adaptive.dart`.

**2026-12-31: all modules share one page style**
- [x] Reading, Phonological, RAN and Memory now use the same full-screen steps as Handwriting: instructions on lilac, tasks on mint, Back and Next at the bottom. The separate module title and guide screen is gone.
- [x] Reading has a last page to check the words of the recording.
- [x] Tests go through every page of every module, upright and sideways, with large text.
- [x] After Stop, every timed or recorded task shows Try Again, also in full screen. The last attempt is kept until the new one is saved; a failed save can be sent again.
- [ ] Run integration_test/app_flow_test.dart again: it was changed for the new pages but not run (needs a test server).
- [ ] Try the new module pages on the phone.

**2026-12-30: adaptive tests, Profile and finished modules**
- [x] Adaptive tab (now four tabs: Home, Adaptive, Progress, Profile): short tests in memory, sounds, reading and spelling that follow the child's level. They open after a finished screening.
- [x] New Profile page: edit name and phone, change password, help, privacy, sign out.
- [x] A finished module shows a "Well done!" page with Next module, and cannot be done again in the same assessment.
- [x] Task text opens full screen with the timer, Stop and Minimize. The mascot has hands and does different things.

**2026-12-30: Session 2, progress over time, new opening and login pages**
- [x] Session 2 for all four age groups, word for word from ASSESSOR_QUESTION_GUIDE.md (a test compares them): letter sounds (ages 5–7), yes/no rhyming, numbers said backwards. The session is chosen before starting; after a finished Session 1 the app suggests Session 2.
- [x] Ages 11–13 and 14–15 have no answer key for the Session 2 sound questions in the guide, so the assessor judges those answers.
- [ ] **You:** ask your guide whether those answers should be added.
- [x] Progress over time: finished screenings with the same session and age group are compared (times, correct answers, longest number sequence). No percentages and no diagnosis. Also in the PDF report.
- [x] "Waiting to upload" banner on the activity pages.
- [x] Assessor list is calmer: one card, a coloured letter per child, small filters, a filled button only for open screenings.
- [x] Assessor can delete a child from their own list (child page). The parent keeps the child and all data; a new invitation brings the child back.
- [x] The orange figure looks around and blinks (still when the phone is set to reduce animations), with soft clay shading.
- [x] Opening and login pages: poster headline (Anton) and tilted name (Titan One). Both fonts are free. Text a child reads stays in Lexend.
- [x] Celebration: the orange figure claps after each completed module; a full page with confetti when the assessment is finished. The praise never depends on the answers.
- [x] integration_test/app_flow_test.dart rewritten for the current app (sign-up, both sessions, comparison).
- [x] Fixed: signing in could fail after the server had been unused for a while (Neon closes idle connections).
- [x] Password sign-in is faster (about 1 second instead of 3); existing passwords still work.
- [ ] Try Session 2, the celebrations, the comparison and deleting a child on the phone.

**2026-12-30: three tabs, typed Memory answers**
- [x] Bottom bar is Home, Progress, Profile; black with white text.
- [x] Home holds the children and their screenings: one button per child starts or continues a screening. The Children and Tests tabs are gone.
- [x] Progress tab: past screenings, their answers and the PDF report, per child.
- [x] Parent and assessor have different first tabs. Parent: Home with a large card per child. Assessor: Children, a list with search, status filters and open screenings first.
- [x] No repeated buttons: assessments start only on the first tab, history and report are only in Progress, the child page has details, sharing and consent.
- [x] The parent role is shown as "Parent".
- [x] Fixed: an answer changed while offline could upload the old answer.
- [x] Easy-to-read database tables: in the Neon console open Tables and choose the schema `overview` (users, children, assessments, answers, recordings, photos). They are views: always up to date, and they hold no data of their own.
- [ ] Remove the old automatic test accounts from October (needs the owner's yes).
- [x] Progress tracking built: it shows what changed. Changing the difficulty of the test by itself is not built; agree on that with your guide first.
- [ ] Try the new tabs and the Memory module on the phone.

**2026-12-30: new look**
- [x] Whole app restyled: mint and lilac pages, outlined cards, violet pill buttons and an orange cloud mascot (drawn in code, no image files). All functions kept.
- [x] New opening screen, and a five-page introduction shown once on a new device (Skip leaves it).
- [x] No mascot beside the child's task itself, so it does not distract.
- [x] Module buttons are full width; screens checked on a small phone with large text.
- [x] Assessment workflow and activity pages follow `prompt_ui.md` too: headline, mascot card, two-column grid, progress boxes, one main button at the bottom.
- [x] Handwriting instructions are formal, on both servers and in ASSESSOR_QUESTION_GUIDE.md.
- [x] New accounts must choose Parent or Assessor (nothing is chosen beforehand). Google sign-in says so when the email already has an account.
- [x] New test runs a whole session and presses every assessment button (test/assessment_flow_test.dart).
- [x] Screens fit when the phone is turned sideways, and a running timer is kept (test/landscape_test.dart).
- [x] Handwriting photos: after each task (Copying, Dictation) a cue asks for its photo before the next task starts. The photo is shown, and can be retaken or deleted. Kept in the Neon database (table `handwriting_photos`); also shown in the finished assessment. Works offline like recordings.
- [ ] Try a handwriting photo on the phone (camera, gallery, delete).
- [x] The photo is required before the next task. Photos have their own parent consent (Add Child and the child page); without it the steps go on without photos. Children added earlier need this consent switched on.
- [x] Handwriting text has one readable size for every age; long text scrolls instead of shrinking.
- [x] Reading: the recording is turned into words by Deepgram and shown to the assessor and the parent to check. Needs its own parent consent; works once the key is on the server. Words are kept in `audio_recordings.transcript`.
- [ ] Try the new look on the phone and say what to change.

**2026-12-17**
- [x] A module now opens only once its questions have loaded (fixes the white page shown on a slow connection).
- [x] Pressing Start on a module starts the assessment too (no white "start the assessment" page).
- [x] Handwriting opens straight at step 1; a missing date of birth can be added by tapping it on the child page.
- [x] Once audio consent is given, the child page shows it as a small shield icon at the top instead of a card.
- [x] Handwriting pages fit one screen: same font and place for instructions; timer above the sentence.
- [x] Child name card removed from the module screens.
- [x] Handwriting is now full-screen steps; "Return to Assessment Activities" button removed (the back arrow stays).
- [x] Test flow checked on all five modules: one question / level / step at a time; Show Questions crash risk fixed.
- [x] Update integration_test/app_flow_test.dart for the step-by-step modules. Run on the laptop against a throwaway server; not on a phone, because it removes the installed app there.
- [x] Handwriting is step by step (instruction, then task with Start / Stop). Pastel style on Children, Tests and the child page; smaller home text; date of birth at child creation (kept on the phone).
- [x] Assessment screen restyled: sky header with progress ring, pastel module tiles.
- [x] A module's guide shows one rule at a time (Next / Back), then the questions.
- [x] Modules open with an animated title, then guide and rules, then the questions.
- [x] "Delete child profile" button on the Profile tab (parents only).
- [x] Age group now picked from the child's age (5–15). Session 1 text checked against ASSESSOR_QUESTION_GUIDE.md.
- [x] Add Session 2 from ASSESSOR_QUESTION_GUIDE.md (new item types: grapheme–phoneme, yes/no rhyming, backward memory).
- [x] One theme file for the whole app; rounded bottom bar; info boxes and disclaimers moved to the privacy policy; home page kept in its earlier layout.
- [x] Results tab is now Assessments: list of screenings, New Assessment button, tap a finished one for its results. Progress tab is still a preview.
- [x] Sign-in lasts until Sign Out (up to a year). Screening restored for parents, with the New Assessment card on Home. Names notice is in the privacy policy only.
- [x] Child name added. It stays on the phones (parent, and assessor via the invitation link); the server only has a random code such as IS-7K4Q2M. PDF shows name and code.
- [x] Sign-in help removed. Google sign-in on an existing password account signs straight in; that account's password then stops working.
- [ ] Publish the Google app (Google Cloud > Google Auth Platform > Audience > Publish app) so any Gmail can sign in. No payment.
- [x] Two roles only (Parent, Assessor). Parent adds children, invites an assessor by one-time link, shares a PDF report. Both parent and assessor can run screenings. Sign Out is on Profile only.
- [ ] Try parent -> invitation -> assessor -> screening -> PDF on a phone. Tappable links need a hosted server.
- [x] Profile tab (name, email, role, privacy policy, sign out).
- [x] Demo children and "Demo" labels hidden (nothing deleted; `INTELLISCREEN_DEMO_PROFILES=true` brings them back).
- [x] Bottom navigation bar: Home, Children, Results, Progress (Results and Progress are still previews).
- [x] Fixed a server crash when loading a child with no screenings.
- [x] New blue colours and Lexend font on the existing screens (layout unchanged).
- [x] Opening screen with logo, name and tagline, then the sign-in page.
- [x] Removed the info box from the dashboard.
- [x] Sign in with Google (code and tests; switched on for builds with the client ID). A first sign-in asks for role and phone.

**2026-12-16: offline use, phase 1**
- [x] Answers, timings and recordings made without internet are kept on the tablet and uploaded later (automatically every 20 s, or "Retry now").
- [x] Banner "N changes waiting to upload" on Home, the children list and assessment screen.
- [x] Finishing a module or the assessment waits until everything is uploaded.
- [x] `PRIVACY.md` added next to the in-app privacy policy.

**2026-12-16: privacy and consent (Dart server + app)**
- [x] Child profile has "Parent/guardian consented to audio recording" with date. Tick it on Add Child, or switch it on/off later on the profile.
- [x] Server refuses recordings (403) for a child without consent. Demo profiles are exempt.
- [x] App shows a Privacy and consent card on real profiles; upload errors explain missing consent.
- [x] Privacy policy screen (lock icon on the dashboard, link on Add Child and on the profile). Contact intelliscreen67@gmail.com.
- [x] Withdrawal: "Delete all data for this child" removes the profile, assessments, answers, results and recording files (server `DELETE /children/{id}`).
- [x] Tests: 63 backend and 37 app tests pass.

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

### Offline use: remaining
- [ ] Phase 2: start assessments and add children offline. Not started: the app must also keep the children list, questions and module statuses on the phone, and mistakes could lose a child's answers. Do it after phase 1 has been tried on a real phone (next line).
- [ ] Try phase 1 on a real tablet: airplane mode during a session, then reconnect.
- [x] Add the "waiting to upload" banner to the activity screens too.

### Smaller items
- [ ] Flutter 3.50 deprecates `package:flutter/material.dart` → move to `material_ui` (notes only, not errors).
- [ ] Delete the Python backend (`backend/app`, `backend/tests`, `requirements.txt`) once a real session runs fine on the Dart server. Decided: Python is NOT updated for consent/offline.

## 📌 Decisions

- 2026-12-30: Children's reading recordings may be sent to Deepgram, only with the parent's consent.
- 2026-12-31: Adaptive = new tests and training; Progress = the child's progress and previous reports. No adaptive tests are given until the user supplies the questions and training methods.
- 2026-12-30 (later): Four tabs: adaptive tests got their own tab. This replaces the next line.
- 2026-12-30: Three tabs only. Progress tracking and the report are one page; adaptive progress tracking will be added there.
- 2026-12-30: Memory is not recorded; the adult types exactly what the child said.
- 2026-12-30: New look follows the "Maker" reference; green-lime is used where the reference has yellow, because of the "remove yellow" note below.
- 2026-12-10: Backend moves to Dart; Python is kept as a backup for now.
- 2026-12-10: Target devices: Android tablets and phones.
- 2026-12-10: App ID `com.intelliscreen.app`.
- 2026-12-10: Hosting must be free → Render (server) + Cloudflare R2 (recordings) + Neon (database).
- 2026-12-10: Render + Cloudflare postponed; for now the server runs on the laptop and recordings are saved there.
- 2026-12-10: Offline saving: yes. Stay signed in: yes, 7 days.
- 2026-12-10: Parents consent to recordings; children are identified only by codes; contact intelliscreen67@gmail.com.
- 2026-12-16: Consent and withdrawal built on the Dart server first; Python backup not updated, to be deleted once the Dart server is proven.
- 2026-12-10: Recordings are deleted after features are extracted: on command for now, automatically once the model is good.

make instructions formal (done: handwriting script, and the parent/assessor instructions of every module; the scripts read to the child in Reading, RAN and Memory are unchanged)
handwriting dataset photo saved to db (done)
reading audio extraction of words using deepgram (done)
memory data should be typed (done: no audio; the numbers the child said are typed for each trial)


get the complete problems of the projecgt