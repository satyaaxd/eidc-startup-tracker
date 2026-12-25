"""Permanent task links and task activity."""
from alembic import op

revision = "002_tasks"
down_revision = "001_registry"


def upgrade():
    op.execute("""
    CREATE SEQUENCE task_number;
    CREATE TABLE tasks (
        id text PRIMARY KEY DEFAULT ('TASK-' || to_char(nextval('task_number'), 'FM9999999999999990000')),
        startup_id text NOT NULL REFERENCES startups(id) ON DELETE RESTRICT,
        assignee integer NOT NULL REFERENCES members(id),
        category text NOT NULL,
        description text NOT NULL CHECK (btrim(description) <> ''),
        priority text NOT NULL CHECK (priority IN ('Low','Medium','High','Urgent')),
        status text NOT NULL CHECK (status IN ('Not Started','In Progress','Waiting','Blocked','Completed','Cancelled')),
        next_action text NOT NULL DEFAULT '',
        deadline date,
        unscheduled_reason text NOT NULL DEFAULT '',
        current_update text NOT NULL DEFAULT '',
        start_date date,
        completed_date date,
        progress_level text NOT NULL DEFAULT '',
        waiting_on text NOT NULL DEFAULT '',
        follow_up date,
        remarks text NOT NULL DEFAULT '',
        cancellation_reason text NOT NULL DEFAULT '',
        created_by integer NOT NULL REFERENCES members(id),
        updated_by integer NOT NULL REFERENCES members(id),
        created_at timestamptz NOT NULL DEFAULT now(),
        updated_at timestamptz NOT NULL DEFAULT now(),
        version integer NOT NULL DEFAULT 1,
        CHECK (status IN ('Completed','Cancelled') OR
            (btrim(next_action) <> '' AND (deadline IS NOT NULL OR btrim(unscheduled_reason) <> ''))),
        CHECK (status <> 'Waiting' OR btrim(waiting_on) <> ''),
        CHECK (status <> 'Blocked' OR btrim(remarks) <> ''),
        CHECK (status <> 'Completed' OR completed_date IS NOT NULL),
        CHECK (status <> 'Cancelled' OR btrim(cancellation_reason) <> '')
    );
    CREATE INDEX tasks_by_startup ON tasks(startup_id);
    CREATE INDEX tasks_by_owner ON tasks(assignee, deadline);
    CREATE FUNCTION keep_task_link() RETURNS trigger LANGUAGE plpgsql AS $$
    BEGIN
        IF OLD.id IS DISTINCT FROM NEW.id OR OLD.startup_id IS DISTINCT FROM NEW.startup_id
        THEN RAISE EXCEPTION 'Task ID and startup link are permanent'; END IF;
        RETURN NEW;
    END $$;
    CREATE TRIGGER permanent_task BEFORE UPDATE ON tasks FOR EACH ROW EXECUTE FUNCTION keep_task_link();
    CREATE TABLE task_events (
        id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
        task_id text NOT NULL REFERENCES tasks(id) ON DELETE RESTRICT,
        actor integer NOT NULL REFERENCES members(id),
        happened_at timestamptz NOT NULL DEFAULT now(),
        fields text[] NOT NULL,
        status text NOT NULL,
        current_update text NOT NULL,
        cancellation_reason text NOT NULL
    );
    CREATE INDEX task_history ON task_events(task_id,id);
    """)


def downgrade():
    op.execute("""
    DROP TABLE task_events, tasks;
    DROP FUNCTION keep_task_link();
    DROP SEQUENCE task_number;
    """)
