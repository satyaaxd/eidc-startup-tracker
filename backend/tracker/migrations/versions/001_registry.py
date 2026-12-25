"""Create tracker identities, startup registry and activity log."""
from alembic import op

revision = "001_registry"
down_revision = None


def upgrade():
    op.execute("""
    CREATE TABLE members (
        id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
        name text NOT NULL,
        role text NOT NULL CHECK (role IN ('Administrator','Record Owner','Team Member','Reviewer','Read-only')),
        active boolean NOT NULL DEFAULT true,
        demo boolean NOT NULL DEFAULT false
    );
    CREATE SEQUENCE startup_number;
    CREATE TABLE startups (
        id text PRIMARY KEY DEFAULT ('EIDC-STARTUP-' || to_char(nextval('startup_number'), 'FM9999999999999999000')),
        name text NOT NULL CHECK (btrim(name) <> ''),
        founder text NOT NULL DEFAULT '',
        contact text NOT NULL DEFAULT '',
        department text NOT NULL DEFAULT '',
        problem text NOT NULL DEFAULT '',
        solution text NOT NULL DEFAULT '',
        support text NOT NULL DEFAULT '',
        stage text NOT NULL,
        status text NOT NULL DEFAULT 'Discovered',
        verification text NOT NULL DEFAULT 'Unverified',
        owner integer NOT NULL REFERENCES members(id),
        created_by integer NOT NULL REFERENCES members(id),
        updated_by integer NOT NULL REFERENCES members(id),
        created_at timestamptz NOT NULL DEFAULT now(),
        updated_at timestamptz NOT NULL DEFAULT now(),
        version integer NOT NULL DEFAULT 1
    );
    CREATE FUNCTION lock_startup_id() RETURNS trigger LANGUAGE plpgsql AS $$
    BEGIN
        IF OLD.id IS DISTINCT FROM NEW.id THEN RAISE EXCEPTION 'Permanent startup ID'; END IF;
        RETURN NEW;
    END $$;
    CREATE TRIGGER immutable_id BEFORE UPDATE ON startups FOR EACH ROW EXECUTE FUNCTION lock_startup_id();
    CREATE TABLE startup_events (
        id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
        startup_id text NOT NULL REFERENCES startups(id),
        actor integer NOT NULL REFERENCES members(id),
        happened_at timestamptz NOT NULL DEFAULT now(),
        fields text[] NOT NULL,
        status text NOT NULL,
        verification text NOT NULL
    );
    """)


def downgrade():
    op.execute("""
    DROP TABLE startup_events, startups, members;
    DROP FUNCTION lock_startup_id();
    DROP SEQUENCE startup_number;
    """)
