"""Keep the current pitch deck and its rendered slides together."""
from alembic import op

revision = '004_pitch_decks'
down_revision = '003_sample'


def upgrade():
    op.execute("""
        CREATE TABLE startup_pitch_decks (
            startup_id text PRIMARY KEY REFERENCES startups(id),
            document bytea NOT NULL,
            slides jsonb NOT NULL,
            uploaded_by integer NOT NULL REFERENCES members(id),
            uploaded_at timestamptz NOT NULL DEFAULT now(),
            version integer NOT NULL DEFAULT 1
        )
    """)


def downgrade():
    op.drop_table('startup_pitch_decks')
