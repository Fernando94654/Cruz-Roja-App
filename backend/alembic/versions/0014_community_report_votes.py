"""community report votes

Confirmations and false flags were two identical tables that the code
kept mutually exclusive. One table with the vote as a column lets the
primary key enforce one vote per user per report.

Revision ID: 0014
Revises: 0013
Create Date: 2026-12-01 20:10:00
"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql


revision = '0014'
down_revision = '0013'
branch_labels = None
depends_on = None

report_vote = postgresql.ENUM('confirm', 'flag', name='report_vote')
OLD = {'confirm': 'community_report_confirmations', 'flag': 'community_report_flags'}


def vote_table(name):
    op.create_table(name,
    sa.Column('report_id', sa.Uuid(), nullable=False),
    sa.Column('user_id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.ForeignKeyConstraint(['report_id'], ['community_reports.id'], name=op.f(f'fk_{name}_report_id_community_reports'), ondelete='CASCADE'),
    sa.ForeignKeyConstraint(['user_id'], ['users.id'], name=op.f(f'fk_{name}_user_id_users'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('report_id', 'user_id', name=op.f(f'pk_{name}'))
    )
    op.execute(f'ALTER TABLE {name} ENABLE ROW LEVEL SECURITY')


def upgrade():
    report_vote.create(op.get_bind())
    op.create_table('community_report_votes',
    sa.Column('report_id', sa.Uuid(), nullable=False),
    sa.Column('user_id', sa.Uuid(), nullable=False),
    sa.Column('vote', postgresql.ENUM(name='report_vote', create_type=False), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.ForeignKeyConstraint(['report_id'], ['community_reports.id'], name=op.f('fk_community_report_votes_report_id_community_reports'), ondelete='CASCADE'),
    sa.ForeignKeyConstraint(['user_id'], ['users.id'], name=op.f('fk_community_report_votes_user_id_users'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('report_id', 'user_id', name=op.f('pk_community_report_votes'))
    )
    op.execute('ALTER TABLE community_report_votes ENABLE ROW LEVEL SECURITY')
    # A flag wins if both somehow exist, since it can hide a false report
    for vote in ('flag', 'confirm'):
        op.execute(f"INSERT INTO community_report_votes (report_id, user_id, vote, created_at) "
                   f"SELECT report_id, user_id, '{vote}', created_at FROM {OLD[vote]} ON CONFLICT DO NOTHING")
    for table in OLD.values():
        op.drop_table(table)


def downgrade():
    for vote, table in OLD.items():
        vote_table(table)
        op.execute(f"INSERT INTO {table} (report_id, user_id, created_at) "
                   f"SELECT report_id, user_id, created_at FROM community_report_votes WHERE vote = '{vote}'")
    op.drop_table('community_report_votes')
    report_vote.drop(op.get_bind())
