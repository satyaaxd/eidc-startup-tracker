# EIDC Startup Tracker • local preview

The Flutter web build and FastAPI are served on one origin. The local tracker uses email and password accounts with eight-hour sessions. Accounts, startup profiles and audit events persist in PostgreSQL. This local setup has no email verification, password recovery or institutional single sign-on. Use sample records while testing.

From the link directory, with Docker, Flutter and the existing Python virtual environment available, run the following. The first command creates a private backend configuration only if missing.

```sh
cd backend
test -f .tracker.env || venv/bin/python -m tracker.init_local
docker compose --env-file .tracker.env -f tracker/compose.yaml up -d --wait
venv/bin/python -m alembic -c tracker.ini upgrade head
venv/bin/python -m tracker.demo
cd ../flutter_app
flutter pub get
flutter analyze
flutter test
flutter build web --no-web-resources-cdn
cd ../backend
EIDC_TEST_LOCAL=1 venv/bin/python -m pytest -q tests/test_tracker.py tests/test_task_indicators.py
EIDC_ALLOW_SETUP=1 venv/bin/python -m uvicorn tracker.main:app --no-proxy-headers --host 127.0.0.1 --port 18010
```

Open http://127.0.0.1:18010 on a trusted local machine. The first person to complete setup becomes administrator. Keep the server bound to loopback and do not expose setup via a tunnel or reverse proxy. After setup, omit `EIDC_ALLOW_SETUP=1` on subsequent launches. Setup closes automatically once a credential exists. The original role picker requires explicitly setting `EIDC_LOCAL_DEMO=1` on a separate local database without enrolled users. Seeded names have no login until invited.

Use Team to create an active member, check the role, then select Invite member. Share the single-use code privately. Whoever uses it first can claim that role and choose an email address. Codes expire in 24 hours and issuing another invalidates the previous one. Use Settings to change a password while signed in. Changing a password revokes other sessions. Keep the first password safe. There is no automated recovery yet.

Use Administrator to assign an owner or change incubation status. Record Owners can edit their own startups. Other roles have read access without contact details. The profile currently requires a working name. Formal team permissions are provisional.

Tests roll back profile changes but consume PostgreSQL sequence numbers. Gaps are expected. Stop the API with Ctrl+C. Stop the database from backend with `docker compose --env-file .tracker.env -f tracker/compose.yaml stop`. Keep the local environment file with its matching database volume.

## Incubation tasks

Open a startup and choose Add task to lock in its ID, or open Tasks and search for an existing startup by name or ID. The link stays fixed after save. Task names in the list come from the work description, while startup names are looked up on each refresh.

Administrators and owners of the linked startup can assign eligible active members. Other record owners and team members can create work for themselves and update their own assignments. Reviewers and read-only members can inspect tasks and history. These preview permissions require team confirmation before rollout.

The reporting timezone defaults to Asia/Kolkata. Due soon includes today through seven days ahead. Stale starts at 14 days with no changes. Waiting tasks need a dependency and can carry a follow-up date. Blocked tasks need remarks. Closing work preserves the record and never updates the formal startup status.

## Dashboard

The default page reads the same authenticated /api/workspace response as Startups and Tasks. Refresh in the header to pick up changes from another session. Saving a profile or task refreshes the records automatically. Cmd+K or Ctrl+K opens search. Select a monthly chart point for its registration list.

The six dashboard stages group existing incubation statuses for display. Founder Outreach includes Not Approached, Contacted and Founder Interested. Support in Progress includes application and review. On Hold, Referred and Closed are separate statuses outside the six steps. All startup records contribute to the portfolio denominator. Counts and drill-downs share predicates in lib/portfolio.dart. My Tasks in this workspace lists active assignments. Completed and cancelled records are available through the task status filters.

## Sample data and startup PDFs

Install the backend requirements and run the latest tracker migrations. For PDF integration tests install requirements-test.txt. To populate the local demo once, run `venv/bin/python -m tracker.sample_portfolio` from backend after seeding the demo members. It refuses non-preview databases and skips the entire batch if sample startups already exist. Samples remain in the local database across restarts. Dates are relative to the seeding date and age normally.

Open Startups and choose a record to open its own page. The report appears beside the profile on desktop and under PDF preview on smaller screens. Select the page image to zoom, or use Download PDF to save that exact report. The API renders the current profile and all its tasks in memory, including completed and cancelled tasks. The PDF omits contact details when the current role lacks access. Treat downloaded files as internal snapshots.

## College Google sign-in

Use a Google OAuth **Web application** client owned by the college or project. In [Google Auth Platform](https://console.cloud.google.com/auth/clients), configure the consent screen and authorize the exact JavaScript origin used by the browser, including the port. For the local build use `http://localhost:18010` and open the tracker at that origin. If using `http://127.0.0.1:18010`, register that origin separately. There is no redirect route or client secret for this popup flow. See [Google's web client setup guide](https://developers.google.com/identity/gsi/web/guides/get-google-api-clientid).

Add the two settings below to the existing private `backend/.tracker.env` file, substituting real values. Leave the database settings in place. Restart the API and reload the browser. No Flutter rebuild is needed for configuration changes.

```dotenv
EIDC_GOOGLE_CLIENT_ID=REPLACE-ME.apps.googleusercontent.com
EIDC_GOOGLE_DOMAINS=college.example
```

Separate multiple approved domains with commas. Both the verified email domain and the Google Workspace hosted domain must be in the list. The sign-in button stays hidden when either setting is missing. Avoid consumer email domains. Only the public client ID is needed.

For a new workspace, the local first administrator can choose Google at setup. Other new accounts require a Team invitation. Enter the code under **I have an invitation code** before choosing Google. For an existing password account, use the same college email, enter the tracker password when prompted and select Google again to link once. Later sign-ins use the verified Google subject ID. Existing roles and password access are preserved. Google-only accounts manage their password through Google.

Before rollout, test with an approved college account and a disallowed account. The automated tests simulate Google's token verifier and do not use real credentials.
