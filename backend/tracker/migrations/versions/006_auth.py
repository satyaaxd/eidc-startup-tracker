"""Local credentials, invitations and revocable sessions."""
from alembic import op

revision = "006_auth"
down_revision = "005_workflow"


def upgrade():
    op.execute("""
        CREATE TABLE credentials (
            member integer PRIMARY KEY REFERENCES members(id),
            email text UNIQUE NOT NULL,
            password_hash text NOT NULL
        );
        CREATE TABLE auth_sessions (
            digest text PRIMARY KEY,
            member integer NOT NULL REFERENCES credentials(member),
            version integer NOT NULL,
            expires timestamptz NOT NULL
        );
        CREATE INDEX auth_member ON auth_sessions(member);
        CREATE TABLE invitations (
            digest text UNIQUE NOT NULL,
            member integer PRIMARY KEY REFERENCES members(id),
            version integer NOT NULL,
            expires timestamptz NOT NULL
        );
        CREATE TABLE login_limits (
            bucket text PRIMARY KEY,
            attempts integer NOT NULL,
            expires timestamptz NOT NULL
        )
    """)


def downgrade():
    op.execute("DROP TABLE login_limits, invitations, auth_sessions, credentials")
