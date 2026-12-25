"""Mark fictional portfolio records independently of their editable details."""
from alembic import op

revision = '003_sample'
down_revision = '002_tasks'


def upgrade():
    op.execute("ALTER TABLE startups ADD COLUMN is_sample boolean NOT NULL DEFAULT false")


def downgrade():
    op.execute("ALTER TABLE startups DROP COLUMN is_sample")
