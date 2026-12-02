"""location sharing per user

shares_location was written to every circle_members row of a user and
read back with all(), so it was one setting stored many times.

Revision ID: 0015
Revises: 0014
Create Date: 2026-12-01 20:20:00
"""
from alembic import op
import sqlalchemy as sa


revision = '0015'
down_revision = '0014'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('users', sa.Column('shares_location', sa.Boolean(), server_default='true', nullable=False))
    op.execute('UPDATE users u SET shares_location = m.shares FROM '
               '(SELECT user_id, bool_and(shares_location) AS shares FROM circle_members GROUP BY user_id) m '
               'WHERE m.user_id = u.id')
    op.drop_column('circle_members', 'shares_location')


def downgrade():
    op.add_column('circle_members', sa.Column('shares_location', sa.Boolean(), server_default='true', nullable=False))
    op.execute('UPDATE circle_members m SET shares_location = u.shares_location FROM users u WHERE u.id = m.user_id')
    op.drop_column('users', 'shares_location')
