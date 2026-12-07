# Enlace Vital

iPhone app for Cruz Roja Mexicana that turns an emergency call into a complete, located report in under a minute.

<p align="center">
  <img src="docs/screenshots/01-emergencia.png" width="150" alt="Emergency">
  <img src="docs/screenshots/02-reporte.png" width="150" alt="Report">
  <img src="docs/screenshots/04-primeros-auxilios.png" width="150" alt="First aid">
  <img src="docs/screenshots/07-familia.png" width="150" alt="Family">
  <img src="docs/screenshots/08-alertas.png" width="150" alt="Alerts">
</p>

**Contents:** [Problem](#the-problem) · [Features](#what-the-app-does) · [Quick start](#quick-start) · [Architecture](#architecture) · [Database](#database) · [Workflows](#key-workflows) · [API](#api-reference) · [Development](#development) · [Stack](#stack)

## The problem

During an emergency, people are nervous. They don't know the exact address, they forget what the operator needs, and the call takes minutes before anyone is dispatched. Meanwhile nobody guides them on what to do, and their family doesn't find out until much later.

## What the app does

| Feature | What it solves | Owner |
|---|---|---|
| Emergency report | Type or dictate what happens. On-device AI fills the fields Cruz Roja asks for, and the app then opens the phone with Cruz Roja Monterrey ready to call. | Fernando Hernández |
| Medical profile | Blood type, allergies, conditions and medications travel with the emergency report, so paramedics know them before arriving. | Fernando Robles |
| Guided first aid and Learn | Voice instructions step by step while the ambulance arrives, plus video lessons and a short quiz written on the phone by Apple's AI. | Luis Rosales |
| Family circle | Shared location and an "¿Estás bien?" check after an alert. | Daniel González |
| Community alerts | Official alerts for your area and neighbor reports that others confirm, as a list or on a map. | Juan Gastelum |

**Accessibility:** *Modo sencillo* (Perfil → Accesibilidad) replaces the tabs with one screen of large, high-contrast buttons for older adults: report an emergency with a single tap, call 911, or call an emergency contact. The SOS button also works with VoiceOver and Switch Control.

## Quick start

The first-aid assistant's embedding model (`CruzRoja/Resources/EmbeddingGemma.mlpackage`, 138 MB) is stored with [Git LFS](https://git-lfs.com). Install it before cloning, or run `git lfs pull` in an existing clone.

```bash
git lfs install
cp .env.example .env            # set a password, generate MEDICAL_DATA_KEY and JWT_SECRET
docker compose up -d            # local PostgreSQL + PostGIS
cd backend && python3 -m venv .venv && source .venv/bin/activate
pip install -e ".[dev]" && alembic upgrade head
python scripts/seed.py          # demo data (wipes existing data)
uvicorn app.main:app --reload   # http://127.0.0.1:8000/docs
```

Then open `CruzRoja.xcodeproj` in Xcode and run the app. Test account: `user@example.com` / `demo1234` (María López, with medical profile, family circle and a dependent). For the AI features use Xcode 26 with an iOS 26 simulator on a Mac with Apple Intelligence, or an iPhone 15 Pro or newer.

## Architecture

### System

![System](docs/architecture/png/02-system-context.png)

- **iPhone app.** Talks to the Web API over HTTPS with JSON and a Bearer JWT.
- **On the device.** AI report filling (Apple Foundation Models, with keyword rules as fallback), dictation and voice guidance, GPS and maps, the CPR camera coach, the first-aid search (Core ML) and offline copies of guides and profiles. These keep working with little or no connectivity.
- **Operator.** After the report is sent, the app opens the phone with the Cruz Roja Monterrey number ready to call. The saved report is also available in any browser, where the operator sees a server-rendered page (`/r/{token}`) with the report, the medical summary and a map. No app or login needed.
- **Backend.** FastAPI on Uvicorn, PostgreSQL with PostGIS. Medical data is encrypted.

### iOS app

![iOS app](docs/architecture/png/03-ios-app.png)

The app uses SwiftUI with **MVVM**, organized by feature:

- **View.** Draws the UI, no business logic.
- **ViewModel.** `@MainActor @Observable`; holds the screen state and exposes `async` actions.
- **Model.** Plain `Codable`, `Sendable` value types.
- **Services.** Each is a protocol with an API and a Mock implementation, so the same screen runs against the real API, in previews and tests, or in demo mode.
- **AppContainer.** The composition root: builds every service once (`.live` real, `.preview` mocks) and injects them into each ViewModel.
- **Core.** Code shared by features: networking, offline copies, on-device AI checks, speech, location, phone numbers, session, design components, demo mode and logging.

![iOS folders](docs/architecture/png/05-folders-ios.png)

### Web API

![Web API](docs/architecture/png/04-web-api.png)

A request goes through these steps:

1. `main.py` routes it to a router (the controller).
2. The router resolves its dependencies (`get_current_user`, the DB session) with `Depends()`.
3. It validates the body with a Pydantic schema.
4. It reads or writes the SQLAlchemy models, directly or through `services/`, encrypting or decrypting medical data with `crypto.py`.
5. It returns a response schema, the JSON view.

![Web API folders](docs/architecture/png/06-folders-backend.png)

### Why each part is built this way

| Component | Architecture | Why |
|---|---|---|
| iOS app | MVVM with protocol services and a composition root | SwiftUI binds directly to `@Observable` ViewModels; protocols allow mocks for previews, tests and demos. |
| Web API | Layered: routers, schemas, services, models | Keeps HTTP, the JSON contract and persistence apart, one module per resource. |
| Operator page | Server-rendered HTML from the API | Works in any browser with no install; access needs the random token. |
| Database | Relational with PostGIS and Row Level Security, versioned with Alembic | Integrity through foreign keys, geographic queries, and no access through the public data API. |
| AI report filling | Strategy with fallback | Data stays on the device and there is always a result. |

## Database

![Database](docs/architecture/png/01-database.png)

PostgreSQL with PostGIS, 17 tables. `users` is the central entity and almost every other table references it. The diagram shows key columns only; `docs/architecture/src/gen_database.py` draws it from the SQLAlchemy models.

- **Keys.** UUID primary keys generated by the database. Join tables use composite keys: `circle_members`, `community_report_votes` (one vote per user per report) and `lesson_completions`.
- **Medical data.** Allergies, conditions and medications are `bytea` encrypted with Fernet (`MEDICAL_DATA_KEY`; keep it, without it they can't be read). `medical_profiles` holds the user's own profile (`relationship` is null, at most one per user) and those of the people they look after; `emergency_contacts` belong to a profile.
- **Locations.** PostGIS `geography` columns (SRID 4326) with GiST indexes, used to find alerts and reports near the user.
- **Access.** Row Level Security is on for every table with no policies, so only the backend reaches the data. New tables need `ALTER TABLE ... ENABLE ROW LEVEL SECURITY` in their migration (`tests/test_security.py` fails otherwise).
- **Migrations.** Alembic, `0001` to `0017`, is the only source of the schema. `0013`-`0017` removed repeated data: dependents moved into `medical_profiles`, confirmations and flags into `community_report_votes`, `shares_location` into `users`, unused columns were dropped, and topic titles and their guides moved into `kb_topics`. Every migration has a working `downgrade`.

## Key workflows

### Emergency report

![Emergency report](docs/architecture/png/08-report-autofill-flow.png)

1. **Report.** `EmergencyView` asks for confirmation and runs a 5-second countdown to cancel. `ReportView` takes the description, typed or dictated in Spanish.
2. **Fill.** `FallbackReportExtractor` checks whether Apple Intelligence is available. If it is, `FoundationModelReportExtractor` fills a `@Generable ReportDraft` (`@Guide` limits each field to the valid options) and writes a summary, all on the iPhone. If not, `RuleBasedReportExtractor` fills the fields with Spanish keywords and the screen says why.
3. **Locate.** `CoreLocationService` returns one GPS fix and its address.
4. **Send.** `SummaryView` posts to `POST /emergency-reports`, attaching the medical profile when the report is for the user. The API stores it with a PostGIS point and returns a `share_url` with a random token.
5. **Operator.** The app opens the dialer with the Cruz Roja Monterrey number; `GET /r/{token}` shows the report, medical profile and map.
6. **Ambulance.** `AmbulanceTracker` starts, and `AmbulanceStatusBar` shows the time left on the following screens.

Design decisions: the AI runs on the device so the description never leaves the phone; keyword rules keep it working without Apple Intelligence; the SOS button needs a 3-second hold but also has an accessibility action, and *Modo sencillo* starts it with one tap. Code: `CruzRoja/Features/Emergency/`, `backend/app/routers/emergency_reports.py`.

### CPR coach

![CPR coach](docs/architecture/png/07-cpr-coach-flow.png)

The front camera and Apple Vision (`VNDetectHumanBodyPoseRequest`) find the rescuer's shoulders, elbows and wrists in each frame. The app counts compressions from the shoulder height, checks that the arms are straight (elbow angle ≥ 160°) and speaks at most one correction every 4 s, in this order: no compression for 3 s ("Continúa las compresiones"), bent arms ("Estira los brazos"), under 100 per minute ("Más rápido"), over 120 ("Más lento"), otherwise "Bien, sigue así". The simulator has no camera, so it uses a synthetic rescuer at 110 per minute. Code: `CruzRoja/Features/CPRCoach/`.

`prototypes/cpr-coach/` is the laptop prototype it was ported from (MediaPipe instead of Vision; `metrics.py` and `CPRMetrics.swift` use the same thresholds and give the same counts on the recorded demos):

```bash
cd prototypes/cpr-coach && uv sync && bash models/download.sh
uv run python -m cpr_coach                     # webcam 0; --record demo.mp4 or --video demo.mp4
uv run pytest                                  # synthetic compressions at 80-140 per minute
```

Place the laptop beside the rescuer, about 1.5 m away at chest height, so both arms and the hip are visible.

### First-aid assistant (RAG)

`GET /knowledge` returns the first-aid texts (`kb_chunks`, two per topic: how to recognize it and what to do) with their vectors and their topic's title and guide. The app saves them, embeds each question on the phone, scores every chunk by cosine similarity and groups them by topic. Apple's on-device model picks the best of the top 5 topics and answers from its texts; phones without it show the top topic's texts as they are. If the search fails, keyword guides take over.

- **Embedding model.** Google's EmbeddingGemma, converted to Core ML by `tools/embedding-model/convert.py` (Latin-script vocabulary, 4-bit weights). On 40 everyday questions it finds the right topic first 34 times (multilingual-e5-small 28, Apple's NLContextualEmbedding 13). On 96 held-out questions, search alone gets 74 right and with Apple's model picking 87.
- **Content.** `backend/scripts/knowledge_content.py` holds the topics, sources, the guide for each topic and the 32 texts. It is a draft until Cruz Roja reviews it.
- **Updating.** `python -m scripts.load_knowledge` (on a Mac with Xcode) inserts new texts, computes missing vectors with the app's own `Embedder.swift` and rewrites the app's `knowledge.json`. Editing a text clears its vector until this runs again.

### Guides and lessons

`GET /guides` returns the step-by-step emergency protocols; the app keeps its last copy and bundled guides for when it is offline. `GET /lessons` returns the YouTube lessons in order, each with an optional guide. The app plays them in `WKWebView` with YouTube's controls and stops the voice guidance when a video starts. Completed lessons are saved on the device first and synced when the user is signed in. After a lesson that has a guide, the app asks Apple's on-device model to write three multiple-choice questions using only that lesson's texts; the person sees the right answer, an explanation and a score, and getting two of three completes the lesson. Phones without Apple Intelligence do not show the quiz.

## API reference

Interactive docs at `/docs` when the server runs. Endpoints marked 🔒 need `Authorization: Bearer <token>` from `POST /auth/login` (`{"email", "password"}`); the user always comes from the token, never from the URL.

| Method | Path | Description |
|---|---|---|
| POST | `/auth/login` | Returns `access_token` |
| GET · PUT | `/me/medical-profile` 🔒 | My medical profile (404 if none; PUT replaces it) |
| GET · POST | `/me/dependents` 🔒 | People I look after (at most 10, 409 beyond) |
| GET · PUT · DELETE | `/me/dependents/{id}` 🔒 | One of them (404 if it belongs to someone else) |
| POST | `/emergency-reports` | Stores a sent report, returns `{id, share_url}` |
| GET | `/r/{token}` | Operator page: summary, map and details (HTML) |
| GET | `/family` 🔒 | My family: members, invitations, pending check, `shares_location` |
| POST | `/family/invitations` 🔒 | Invite `{name, contact, relationship}` (10-digit phone or email) |
| DELETE | `/family/invitations/{id}` 🔒 | Cancel an invitation I sent |
| POST | `/family/invitations/{id}/accept` · `/decline` 🔒 | Answer an invitation |
| POST | `/family/members/{id}/wellbeing-check` 🔒 | Ask "¿Estás bien?" |
| POST | `/family/wellbeing-answer` 🔒 | Answer `{status: ok \| need_help}` |
| DELETE | `/family/members/{id}` 🔒 | Remove someone (circle admin only) |
| PUT | `/family/sharing` 🔒 | `{shares_location}` |
| GET | `/alerts/official` · `/alerts/official/near/{lat}/{lon}` | Official alerts with the center of their area (`latitude`, `longitude`), all or near a point |
| GET · POST | `/alerts/reports` · `/alerts/reports/near/{lat}/{lon}` | Community reports with their approximate location (rounded to about 100 m); POST creates one 🔒 |
| POST · DELETE | `/alerts/reports/{id}/confirm` · `/flag` 🔒 | Confirm a report or flag it as false, or undo it |
| GET | `/guides` · `/lessons` · `/knowledge` | Public catalogs (503 if the database fails) |
| GET · POST | `/lessons/completions` 🔒 | My completed lessons; POST `{lesson_ids}` marks them |
| DELETE | `/lessons/{id}/completion` 🔒 | Undo a completion |

Medical profile validation: `full_name` required; `blood_type` one of `A+ A- B+ B- AB+ AB- O+ O- unknown`; `date_of_birth` not in the future; phones have 10 digits; at most 20 items per list and 5 contacts; blanks and duplicates are dropped.

```json
{
  "full_name": "María López",
  "date_of_birth": "1958-03-14",
  "blood_type": "O+",
  "allergies": ["Penicilina"],
  "conditions": ["Asma"],
  "medications": ["Salbutamol"],
  "contacts": [{ "name": "Ana López", "relationship": "Hija", "phone": "8112345678" }]
}
```

Dependents use the same shape plus `relationship` (e.g. "Abuela").

## Deploy

**Database (Supabase)**

1. Create a project at [supabase.com](https://supabase.com) and enable the `postgis` extension (Database → Extensions).
2. Copy the **Session pooler** connection string (Connect → Session pooler). Change `postgresql://` to `postgresql+psycopg://` and add `?sslmode=require`.
3. From your machine, apply the migrations:

   ```bash
   cd backend && source .venv/bin/activate
   DATABASE_URL="<pooler url>" alembic upgrade head
   ```

**API (Render)**

1. At [render.com](https://render.com), choose **New → Web Service** and connect this GitHub repository.
2. Settings:
   - Branch: `main`
   - Root directory: `backend`
   - Runtime: Python 3
   - Build command: `pip install .`
   - Start command: `uvicorn app.main:app --host 0.0.0.0 --port $PORT`
   - Region: Ohio (same as the Supabase region, `us-east-2`)
   - Instance type: Free
3. Environment variables:

   | Variable | Value |
   |---|---|
   | `DATABASE_URL` | Supabase session pooler URL from step 2 |
   | `JWT_SECRET` | Random string: `python -c "import secrets; print(secrets.token_urlsafe(48))"` |
   | `MEDICAL_DATA_KEY` | Fernet key: `python -c "from cryptography.fernet import Fernet; print(Fernet.generate_key().decode())"`. Keep it: without it the stored medical data can't be read |
   | `PUBLIC_BASE_URL` | The service URL, e.g. `https://cruz-roja-app.onrender.com` (used in the operator report link) |
   | `PYTHON_VERSION` | `3.12.8` |

4. Click **Create Web Service**. Every push to `main` deploys again.
5. Check `https://<service>.onrender.com/health` returns `{"status":"ok"}`, then set that URL as `APIConfig.baseURL` in the app.

## Development

```
Cruz-Roja-App/
├── CruzRoja/            iOS app (SwiftUI)
├── CruzRojaTests/       iOS tests, one file per feature (Swift Testing)
├── backend/             Web API (FastAPI), tests in backend/tests
├── tools/               embedding model and knowledge base scripts
├── prototypes/          CPR coach laptop prototype
├── docs/                diagrams, test cases, planning documents, screenshots
└── docker-compose.yml   local PostgreSQL + PostGIS
```

- **Physical iPhone.** The simulator reaches `127.0.0.1`, a device doesn't: run `uvicorn app.main:app --host 0.0.0.0` and set `APIConfig.baseURL` to your Mac's LAN IP. Set `PUBLIC_BASE_URL` in `.env` to an address the operator's phone can reach, since it builds the operator report link.
- **Database shell.** `docker compose exec db psql -U enlace_vital -d enlace_vital`.
- **iOS tests.** Cmd + U in Xcode.
- **Backend tests.** They need a separate local database whose name ends in `_test`; the fixture creates it, runs the migrations, rolls back each test and drops it:

  ```bash
  TEST_DATABASE_URL=postgresql+psycopg://USER:PASSWORD@127.0.0.1:5432/enlace_vital_test .venv/bin/pytest
  ```

- **Adding a backend feature.** Model in `app/models/<feature>.py` (exported from `app/models/__init__.py`) → `alembic revision --autogenerate -m "..."`, review it, `alembic upgrade head` → schemas in `app/schemas/`, endpoints in `app/routers/`, `app.include_router(...)` in `app/main.py` → tests in `tests/test_<feature>.py`.
- **Shared database.** Never run `scripts/seed.py` against it (it truncates tables). Back it up with `pg_dump -Fc` before applying migrations, keep `MEDICAL_DATA_KEY` with the dump, and check `alembic current` first.
- **Diagrams.** Written in [D2](https://d2lang.com) in `docs/architecture/src/` with a shared Lucidchart-like style (`style.d2`). Regenerate:

  ```bash
  cd docs/architecture/src
  ../../../backend/.venv/bin/python gen_database.py > 01-database.d2   # from the SQLAlchemy models
  python3 gen_folders.py                                               # folder trees
  bash render.sh                                                       # all .d2 -> ../png (Docker)
  ```

## Stack

| Part | Technology |
|---|---|
| iOS app | Swift 6, SwiftUI (MVVM), Foundation Models, Speech, Core Location, MapKit, Vision, Core ML, Swift Testing |
| API | Python 3.12, FastAPI, SQLAlchemy 2, GeoAlchemy2, Alembic, Pydantic, JWT, argon2, Fernet encryption, pytest |
| Database | PostgreSQL with PostGIS, Row Level Security on every table |

Test cases are in `docs/TestCases_*.xlsx` and the test plan in `docs/Plan_de_Pruebas_Enlace_Vital.docx`; planning documents are in `docs/planning/`.

Tecnológico de Monterrey, TC2007B, 2026.
