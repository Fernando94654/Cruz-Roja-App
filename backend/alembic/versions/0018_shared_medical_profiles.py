"""shared medical profiles

A person who uses the app keeps one profile and can share it with their
family instead of relatives keeping copies. Emergency contacts that have an
account point to it.

Revision ID: 0018
Revises: 0017
Create Date: 2026-12-03 12:00:00
"""
from alembic import op
import sqlalchemy as sa


revision = '0018'
down_revision = '0017'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('users', sa.Column('shares_medical_profile', sa.Boolean(), server_default='false', nullable=False))
    op.add_column('emergency_contacts', sa.Column('user_id', sa.Uuid(), nullable=True))
    op.create_foreign_key(op.f('fk_emergency_contacts_user_id_users'), 'emergency_contacts', 'users',
                          ['user_id'], ['id'], ondelete='SET NULL')


def downgrade():
    op.drop_constraint(op.f('fk_emergency_contacts_user_id_users'), 'emergency_contacts', type_='foreignkey')
    op.drop_column('emergency_contacts', 'user_id')
    op.drop_column('users', 'shares_medical_profile')
