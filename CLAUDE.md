# PickUp — guidance for Claude

PickUp (code name Günce; the repo, targets and Worker keep that name) is Said's personal iPhone app for work that keeps getting interrupted. Its core idea:
**never lose the place you left off.** Tasks are captured in seconds, *parked* with a one-line
"where I left off" note when you switch away, and *resumed* from that note later.

Said usually talks to you from his phone. Reply in **Turkish**, short and direct. Code,
comments, commit messages and README stay in English.

**This repository is PUBLIC.** Read "Security rules" before every change.

## Architecture

| Part | Tech | Path |
| --- | --- | --- |
| iOS app | SwiftUI, iOS 26+, SwiftData cache, WidgetKit, ActivityKit, EventKit, App Intents | `App/`, `Widgets/` |
| Project file | XcodeGen (`project.yml`). Never hand-edit or commit `.xcodeproj` | `project.yml` |
| Backend | Cloudflare Worker (TypeScript) + D1 (SQLite). Sign in with Apple → opaque session tokens | `worker/` |
| Claude access | Remote MCP endpoint `/mcp` on the same Worker, OAuth 2.1 with an in-app pairing code | `worker/src/mcp.ts`, `worker/src/oauth.ts` |
| Delivery | App: GitHub Actions macOS runner → TestFlight. Backend: `deploy-worker.yml` → Cloudflare | `.github/workflows/` |

API reference: `docs/API.md`. Schema changes are new files in `worker/migrations/` (never edit an
applied migration). Run `npm run typecheck` and test locally with `wrangler dev` before pushing;
a push to `main` that touches `worker/` migrates the remote D1 database and deploys.

The cloud session that edits this repo runs on Linux: it cannot build or run the app.
A push to `main` triggers `testflight.yml`, which builds on macOS and uploads to TestFlight;
Said installs the update from TestFlight. So **every push to `main` must compile**. Keep
changes small, check Swift syntax carefully, and say in your reply that the build takes
about 15–20 minutes. If a build fails, read the Actions log (`gh run view --log-failed`)
and fix it.

## Domain rules

- Areas (alanlar): **İş, Hayat, Spor, Yatırım**. Users can add more later; colors and SF Symbols
  live in `areas` rows.
- A task has a status: `inbox`, `active`, `parked`, `done`, `archived`. Subtasks use `parent_id`.
- A task can repeat (`recurrence`: `daily`, `weekdays`, `weekly`; Claude's tools: `repeat`). Completing it
  closes the current round only: it returns to `inbox` with `completed_at`, shows as done until the next
  day/week, and lives in Bugün's "Günlük işler", not the inbox. Repeating tasks are not buildings:
  each "done" adds street furniture (flower bed, planter, blossom tree, birdhouse…) to its district.
- A task has a size (`priority`): 1 Ufak, 2 Orta (default), 3 Büyük. It decides how grand its
  building is in Şehir. Claude's tools call it `size` (`small`, `medium`, `large`).
- **Exactly one active task per user.** Starting a task while another is active auto-parks the
  previous one at once (its next step becomes the note); a banner (iPhone, Mac window and menu bar) then offers "Not yaz" for a
  "nerede kaldın?" line. Nothing asks before the switch. The database enforces this (partial unique
  index) and `POST /v1/tasks/:id/start` does the switch atomically in one D1 batch. Never work around it client-side.
- Every state change writes a row to `task_events` (the "İz" history): created, started,
  parked (with note and reason), resumed, done.
- Park reasons: `waiting` (Yanıt bekliyorum), `need_info` (Bilgi lazım), `later` (Sonra devam).
- **The app must not make people decide.** It is built for people with weak working memory who
  leave work half-done. Every new choice costs them; prefer defaults and asking later:
  - "Ara ver" asks for one line only; reason and reminder sit under a closed "Neden ve
    hatırlatma". An empty note becomes "Sıradaki adım: …".
  - No cap on paused tasks and no blocking sheet; "Toparla" below keeps them in check.
  - A daily 09:30 "Günün toparlanması" notification and the "Toparla" row on Bugün go through
    paused tasks one by one: Devam et / Yarına / Bırak.
  - Size is never asked: it stays Orta unless set under "Büyüklük" in the task's menu (iPhone
    and Mac). Adding a task needs only a title; area and date sit under a closed "Alan ve
    tarih" in the add sheet, and the area is guessed from earlier tasks' titles when not picked.
  - The first screen is a plain list ("Liste"): the task in hand is pinned on top with its
    "Kaldığın yer" note, then paused tasks (with notes), then the inbox. One tap on the circle
    finishes a task; the row opens it. Finished tasks sit under a closed "Biten".
- **Ezan vakitleri** (Istanbul): computed on the device (`Shared/PrayerTimes.swift`, Diyanet's
  method: 18°/17°, temkin −7/+5/+4/+7 min; matches Diyanet's table to the minute). Shown as the
  first row of the Bugün tab, in the "Ezan vakitleri" widget (Lock Screen and Home Screen), in the
  Mac menu bar (next time; minutes left in the last 45), and on Apple Watch (`Watch/`: a small
  watch app plus the same widget as watch face complications, embedded in the iPhone app).
- Reminders are app notifications (Said no longer uses Apple Reminders). Calendar sync is both
  ways: timed tasks go to a dedicated "PickUp" calendar, and calendar events appear in "Bugün"
  (the Bugün tab, with the full day and week behind "Haftayı gör").
- Tasks Claude creates have `created_via = 'claude'`.
- **Voice notes** ("Söyle", the mic in Liste's add field): the note is recorded (.m4a) and turned into
  text by ElevenLabs Scribe through `POST /v1/voice/transcribe` (secret `ELEVENLABS_API_KEY`);
  `SFSpeechRecognizer` (tr-TR) only shows a live preview and stands in when Scribe is not set up.
  The text then goes to `POST /v1/voice`, where Claude
  (`worker/src/voice.ts`, structured output) reads it against the user's open tasks and returns
  a plan (create task, steps, note, set_note, park, schedule, complete, update). The mic on a task's
  "Kaldığın yer" note (in the task's detail) sends `task_id` + `focus: note`, so it rewrites that note. The app applies the plan
  through the ordinary endpoints and offers "Geri al". The Worker stores no transcript; the key is
  the `ANTHROPIC_API_KEY` Worker secret, set by `deploy-worker.yml` from the repository secret.
- **Şehir** (gamification): every top-level task is a building, derived from tasks and İz only
  (`App/Core/City.swift`, nothing entered by hand). Steps raise floors. A site is judged by its
  steps, active or parked alike: no step checked off for 3+ days = stalled, 7+ days = abandoned
  (never destroyed); a task without steps counts the last time it was in hand (latest start or park). Finished after
  a week-long wait = landmark. Levels: Bina, Site (5), Mahalle (15), Şehir (40) finished buildings;
  each level changes the streets (dirt → asphalt and lamps → trees → skyline and lit lamps) and
  is celebrated once. Street props (`city-prop-*`: bush, lamp, bench, tree, fountain, flag, plus tarh, erguvan, saksi, kus
  planted by repeating tasks) appear
  by level beside finished buildings and pop in when Şehir opens; buildings themselves never jump.
  Tapping a building zooms the map in on it (manual pan/zoom, `CityLayout`) and opens its card;
  a task's detail shows its building with its street, at the bottom.
  It is its own world: no real-life rewards.
  Each area builds its own kind in its own district, with roads between: Hayat European homes,
  İş glass offices, Spor sports halls, Yatırım banks (areas added later build homes). Size picks
  the finished building (`city-<kind>-final1…3`); construction stages are shared per kind
  (`city-<kind>-kat1|kat2|kaba|durmus`, `city-temel`); moved-in (iskan) is the finished art lit up.
  Artwork is isometric, warm and soft, normalized to one tile anchor (450×585).

## Design rules

Design source: the "Günce — ekran taslakları" canvas. Follow Apple HIG; use system components.

- Navigation: tab bar with **Liste, Bugün, Şehir** + a separate search tab. Liste opens first
  and is the one place to add ("Yeni görev" field at its top, with the mic); keep it a plain
  to-do list and move anything else to Bugün or a task's detail.
- Task detail, top to bottom: main action, title and details, "Kaldığın yer", steps, then
  "Alan, tarih ve tekrar" (closed unless a date, reminder or repeat is set), "Notlar" with
  "Geçmiş" closed, and the Şehir building last.
- Liquid Glass only on floating chrome (tab bar), never on content.
- Theme "Yumuşak oyun" (soft game): warm cream ground (`ThemeBackground`), SF Rounded type,
  chunky buttons on a ledge (`ChunkyButtonStyle`): brick (`ThemeBrick`) for the one main action,
  sand (`ThemeCard`) for the rest; sage (`ThemeSage`) for progress; accent `AccentColor` (dark
  brick). Colors live in the asset catalog with dark variants. Area colors are for areas only:
  İş indigo, Hayat pink, Spor orange, Yatırım green — always paired with its SF Symbol
  (`briefcase`, `heart`, `figure.run`, `chart.line.uptrend.xyaxis`).
- Signature: park notes are shown in **New York italic** (`.font(.system(.body, design: .serif).italic())`).
  Nothing else uses serif.
- One prominent (filled) button per screen. Targets ≥ 44 pt. Dynamic Type, Dark Mode,
  Reduce Motion and VoiceOver labels are required, not optional.
- UI copy is Turkish, sentence case, plain verbs that say what happens: "Başla", "Ara ver" (park),
  "Devam et" (resume), "Bitti" (done). The construction language lives only in Şehir's story and
  texts, never on buttons.

## Security rules (public repo)

1. **Never commit secrets**: no `.p8`, certificates, provisioning profiles, Cloudflare API
   tokens, APNs key, session/MCP tokens, `.dev.vars` or `.env` files. Secrets live only in
   GitHub Actions secrets and Worker secrets (`wrangler secret put`). `gitleaks` runs on every push.
2. **D1 has no row level security.** Isolation lives in the Worker: every query that touches
   user data must bind `user_id = ?` from the authenticated session — never from the request
   body or URL. A query without that scope is a blocker. Ownership triggers in the schema are
   a second line of defence, not a replacement.
3. Session tokens are random, stored only as SHA-256 hashes, and travel only in the
   `Authorization: Bearer` header. The app ships only the API host, no keys.
4. Workflows: trigger only on `push` to `main` and `workflow_dispatch`. Never add
   `pull_request_target`, never expose secrets to PRs from forks. Default
   `permissions: contents: read`. Pin third-party actions to a full commit SHA.
5. No real personal data in code, fixtures, previews or screenshots. Use invented examples.
6. Tokens on device go to the Keychain, never `UserDefaults`.
