"""Add full-text search support

Revision ID: 002_add_fulltext_search
Revises: 001_initial
Create Date: 2025-11-02 12:00:00.000000

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = '002_add_fulltext_search'
down_revision = '001_initial'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Add generated tsvector columns for full-text search
    op.execute("""
        ALTER TABLE news_item 
        ADD COLUMN title_tsvector tsvector 
        GENERATED ALWAYS AS (to_tsvector('english', title)) STORED
    """)
    
    op.execute("""
        ALTER TABLE news_item 
        ADD COLUMN content_tsvector tsvector 
        GENERATED ALWAYS AS (to_tsvector('english', content)) STORED
    """)
    
    # Create GIN indexes for fast full-text search
    op.execute("""
        CREATE INDEX idx_news_title_fts ON news_item USING GIN(title_tsvector)
    """)
    
    op.execute("""
        CREATE INDEX idx_news_content_fts ON news_item USING GIN(content_tsvector)
    """)


def downgrade() -> None:
    # Drop indexes first
    op.execute("DROP INDEX IF EXISTS idx_news_content_fts")
    op.execute("DROP INDEX IF EXISTS idx_news_title_fts")
    
    # Drop columns
    op.execute("ALTER TABLE news_item DROP COLUMN IF EXISTS content_tsvector")
    op.execute("ALTER TABLE news_item DROP COLUMN IF EXISTS title_tsvector")
