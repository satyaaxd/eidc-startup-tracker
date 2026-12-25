"""Workspace-wide reporting rules and administration history."""
from alembic import op

revision = "005_workflow"
down_revision = "004_pitch_decks"


def upgrade():
    op.execute("""
        ALTER TABLE members ADD COLUMN version integer NOT NULL DEFAULT 1;
        CREATE TABLE workflow_settings (
            singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
            timezone text NOT NULL DEFAULT 'Asia/Kolkata',
            stale_days integer NOT NULL DEFAULT 14 CHECK (stale_days BETWEEN 1 AND 365),
            extra_categories text[] NOT NULL DEFAULT '{}',
            version integer NOT NULL DEFAULT 1
        );
        INSERT INTO workflow_settings DEFAULT VALUES;
        CREATE TABLE admin_events (
            id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
            actor integer NOT NULL REFERENCES members(id),
            happened_at timestamptz NOT NULL DEFAULT now(),
            summary text NOT NULL
        );
    """)


def downgrade():
    op.execute("""
        DROP TABLE admin_events, workflow_settings;
        ALTER TABLE members DROP COLUMN version;
    """)
