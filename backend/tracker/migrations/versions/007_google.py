"""Allow passwords, verified Google identities, or both."""
from alembic import op

revision = "007_google"
down_revision = "006_auth"


def upgrade():
    op.execute("""
        ALTER TABLE credentials ADD COLUMN google_sub text UNIQUE,
            ALTER COLUMN password_hash DROP NOT NULL,
            ADD CONSTRAINT credential_method CHECK (password_hash IS NOT NULL OR google_sub IS NOT NULL);
    """)


def downgrade():
    op.execute("""
        ALTER TABLE credentials ALTER COLUMN password_hash SET NOT NULL,
            DROP CONSTRAINT credential_method, DROP COLUMN google_sub;
    """)
