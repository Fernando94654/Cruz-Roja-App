"""knowledge topics

Each topic's title was repeated as the first line of every chunk and its
guide lived in a map inside the app. kb_topics keeps both once, and
kb_chunks.topic points at it. Chunk texts don't change, so their vectors stay.

Revision ID: 0017
Revises: 0016
Create Date: 2026-12-01 23:00:00
"""
from alembic import op
import sqlalchemy as sa


revision = '0017'
down_revision = '0016'
branch_labels = None
depends_on = None

# Topic -> guide, moved here from RAGFirstAidAssistant.guideForTopic
GUIDES = {
    'paro-cardiaco-rcp-adulto': 'cardiac_arrest',
    'rcp-ninos-bebes': 'cardiac_arrest',
    'atragantamiento-adulto-nino': 'choking',
    'atragantamiento-bebe': 'choking',
    'hemorragia-grave': 'bleeding',
    'quemaduras': 'burn',
    'convulsiones': 'seizure',
    'inconsciente-respira': 'fainting',
}


def upgrade():
    op.create_table('kb_topics',
    sa.Column('id', sa.String(length=120), nullable=False),
    sa.Column('title', sa.Text(), nullable=False),
    sa.Column('guide_id', sa.String(length=80), nullable=True),
    sa.ForeignKeyConstraint(['guide_id'], ['guides.id'], name=op.f('fk_kb_topics_guide_id_guides'), ondelete='SET NULL'),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_kb_topics'))
    )
    op.execute('ALTER TABLE kb_topics ENABLE ROW LEVEL SECURITY')
    # The title is the first line of the topic's first chunk
    op.execute("""
        INSERT INTO kb_topics (id, title)
        SELECT DISTINCT ON (topic) topic, split_part(text, E'\\n', 1)
        FROM kb_chunks ORDER BY topic, id
    """)
    for topic, guide in GUIDES.items():
        op.execute(sa.text("UPDATE kb_topics SET guide_id = :guide WHERE id = :topic "
                           "AND EXISTS (SELECT 1 FROM guides WHERE id = :guide)").bindparams(topic=topic, guide=guide))
    op.create_foreign_key(op.f('fk_kb_chunks_topic_kb_topics'), 'kb_chunks', 'kb_topics', ['topic'], ['id'], ondelete='CASCADE')


def downgrade():
    op.drop_constraint(op.f('fk_kb_chunks_topic_kb_topics'), 'kb_chunks', type_='foreignkey')
    op.drop_table('kb_topics')
