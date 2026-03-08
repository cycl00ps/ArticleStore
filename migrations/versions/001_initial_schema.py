"""Initial schema with hash_key as primary key

Revision ID: 001_initial
Revises: 
Create Date: 2025-11-02 10:00:00.000000

"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

# revision identifiers, used by Alembic.
revision = '001_initial'
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Create news_item table with hash_key as primary key
    op.create_table(
        'news_item',
        sa.Column('hash_key', sa.CHAR(length=40), nullable=False),
        sa.Column('title', sa.Text(), nullable=False),
        sa.Column('url', sa.Text(), nullable=False),
        sa.Column('publisheddate', postgresql.TIMESTAMP(timezone=True), nullable=False),
        sa.Column('content', sa.Text(), nullable=False),
        sa.Column('created_at', postgresql.TIMESTAMP(timezone=True), server_default=sa.text('now()'), nullable=True),
        sa.Column('updated_at', postgresql.TIMESTAMP(timezone=True), server_default=sa.text('now()'), nullable=True),
        sa.PrimaryKeyConstraint('hash_key'),
        sa.UniqueConstraint('url', name='idx_news_url')
    )


def downgrade() -> None:
    op.drop_table('news_item')
