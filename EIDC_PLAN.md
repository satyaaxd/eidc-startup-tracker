# EIDC startup tracker delivery plan

Based on EIDC Startup Tracking Website v1.0, sections 1–15. This plan proposes implementation choices for review.

## Local preview progress

The local Flutter app now supports email/password accounts, one-time administrator setup and invitation codes. The demo role picker is disabled after setup. Keep real contacts and confidential decks out of the preview pending production authentication, account recovery and deployment review.

- **Team workflow** includes task queues, combined filters, follow-ups and the activity timeline under each startup’s overview. Administrators manage local demo accounts on Team. Reassign startups and open tasks before removing a member’s ability to manage them. Settings controls the reporting timezone, stale threshold and extra task categories. The default workflow labels and ID prefixes remain fixed.
- **Weekly review** in Reports uses the same task filters as Tasks. The no-open-task list excludes Incubated, On Hold, Closed and Referred. This working definition needs EIDC review.
- **Monthly report** uses registration dates, recorded pipeline and verification transitions, task creation and completion dates, and cancellation events. Initial recorded states count as entries. Each metric counts distinct record IDs. The owner and category breakdowns use current assignments. Reopened tasks without a completion date leave the completed count. Current overdue work and pipeline counts are live snapshots. Only administrators can download the CSV. It contains counts and record IDs without founder contact fields.
- **Before release** finish production sign-in, workbook migration rehearsal and acceptance testing. Apply tracker migrations from the backend directory with `venv/bin/python -m alembic -c tracker.ini upgrade head` before starting the API.

## Starting point

Build the responsive EIDC frontend in Flutter and Dart under `flutter_app`, targeting web first. Keep FastAPI, SQLAlchemy and Alembic. The React and Vite frontend remains the legacy Scout app and hosts the HTML design reference. Target PostgreSQL for shared use. The local Scout preview uses SQLite. Its discovery jobs, leads and posts are separate from EIDC records. Preserve Scout during development, exclude its unauthenticated routes from the tracker deployment and never promote leads automatically.

Only startups and tasks are business records. Users, permissions, dropdowns and audit events support them. Record dated verification and pipeline transitions from day one so a monthly report can distinguish a startup contacted in March from one whose current status is Contacted. Never infer approval from completed work. Leave TRS and DRS disabled.

## 1. Working foundation

### 1A. Identity and persistence
- Configure the API base URL for local and deployed environments. Set up a separate tracker database and versioned migrations. Test on a fresh PostgreSQL instance.
- Implement sign-in, active accounts and the five roles from section 3. Enforce record scope, contact visibility and formal status changes on the API from the first endpoint. Deny ungranted access, including in lists, history and exports.
- Use database sequences for immutable, unique public IDs. Reserve existing workbook IDs during import. Require one owner per startup, one assignee per task and a restrictive startup foreign key. Capture actors and meaningful changes transactionally.
- Pass when concurrent creates produce distinct IDs, invalid links and linked startup deletion fail, and unauthorised requests cannot read contacts or change status.

### 1B. First screen to demo
- Build responsive navigation and Startups search by ID, name and founder. Show possible matches before save, with human review and no automatic merges.
- Add grouped create/edit forms, section 6 dropdowns, filters and profile detail. Accept incomplete information and preserve system-managed fields.
- Demo a record owner registering a startup, reopening it by ID and editing its name. Verify a read-only user cannot edit it.

### 1C. Linked work
- Build task list, detail and forms. Lock the link from Add Task on a profile. Resolve names by ID. Validate owner, category, description, priority, status, next action, scheduling and status-specific fields on the server.
- Retain completed and cancelled records with completion dates or cancellation reasons. Centralise date indicators for all views.
- Demo two tasks on one startup. Rename it, verify both task views, close both tasks and confirm the startup status stays unchanged.

## 2. Team workflow

Add My Tasks, all section 4.5 views and combined filters, follow-ups, dependencies, blockers, history and admin settings. Calculate dates in the configured reporting timezone. Proposed date convention pending EIDC review is today through day seven inclusive, with stale starting at 14 days since meaningful activity, initially creation. Waiting and blocked work can also be overdue.

Pass when two users see their own queues, a waiting task appears in both overdue and follow-up views, and closed work stays searchable without active flags.

## 3. Dashboard, reports and first release

- Build drill-down counts, weekly review queues including startups needing action without active tasks, and period reports by pipeline, owner and category. Count distinct startup IDs per metric. Provide permission-filtered CSV export.
- Rehearse migration on a copy of both sheets. Map labels and owners, flag duplicates, report every rejected row, load startups before tasks and reconcile counts, sample links and access. Preserve the original read-only and test restore before cutover.
- Release after reconciling each dashboard count to filtered records, testing month boundaries and repeated transitions, and passing section 14 on desktop and mobile. Include keyboard, contrast, empty/error states and cross-role tests.

## 4. Optional reminders

After the core workflows pass, add opt-in deadline, follow-up and blocked alerts, weekly owner digests and monthly summaries. Test retry deduplication, recipient permissions and unchanged business records.

## Decisions before rollout

- Before real data, confirm sign-in provider, team roster and responsibilities, who can register startups, who can record institutional decisions and who needs founder contacts.
- Before reporting, agree on timezone, date boundaries, stage labels, unknown values, action-required statuses and weekly/monthly review owners.
- Before cutover, confirm hosting, deployment and recovery owners, workbook transition date and sole writable system. Defer reminder channels and any scoring until EIDC defines them.
