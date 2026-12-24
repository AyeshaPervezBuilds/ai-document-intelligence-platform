"""give each chat its own documents"""
from alembic import op
import sqlalchemy as sa

revision = "b7e2f0c13a55"
down_revision = "a1c4d9e7f210"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("documents", sa.Column("chat_id", sa.BigInteger(), nullable=True))
    op.create_index("ix_documents_chat_id", "documents", ["chat_id"])
    op.execute("INSERT INTO chat_sessions (user_id, id, title, messages, updated_at) "
               "SELECT DISTINCT user_id, 0, 'Old files', '[]'::jsonb, now() FROM documents")
    op.execute("UPDATE documents SET chat_id = 0")


def downgrade():
    op.drop_index("ix_documents_chat_id", "documents")
    op.drop_column("documents", "chat_id")
    op.execute("DELETE FROM chat_sessions WHERE id = 0")
