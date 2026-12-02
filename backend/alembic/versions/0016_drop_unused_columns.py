"""drop unused columns

Nothing reads these: circles.name (always "Familia"), circles.created_by
(the admin member is the owner), circle_invitations.token (no
accept-by-link endpoint), wellbeing_checks.report_id, users.role and the
devices table (push notifications were never built).

Revision ID: 0016
Revises: 0015
Create Date: 2026-12-01 20:30:00
"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql


revision = '0016'
down_revision = '0015'
branch_labels = None
depends_on = None

user_role = postgresql.ENUM('user', 'paramedic', 'operator', 'admin', name='user_role')
platform = postgresql.ENUM('ios', 'watchos', name='platform')


def upgrade():
    op.drop_constraint('fk_circles_created_by_users', 'circles', type_='foreignkey')
    op.drop_column('circles', 'created_by')
    op.drop_column('circles', 'name')
    op.drop_constraint('uq_circle_invitations_token', 'circle_invitations', type_='unique')
    op.drop_column('circle_invitations', 'token')
    op.drop_constraint('fk_wellbeing_checks_report_id_emergency_reports', 'wellbeing_checks', type_='foreignkey')
    op.drop_column('wellbeing_checks', 'report_id')
    op.drop_column('users', 'role')
    user_role.drop(op.get_bind())
    op.drop_index(op.f('ix_devices_user_id'), table_name='devices')
    op.drop_table('devices')
    platform.drop(op.get_bind())


def downgrade():
    platform.create(op.get_bind())
    op.create_table('devices',
    sa.Column('id', sa.Uuid(), server_default=sa.text('gen_random_uuid()'), nullable=False),
    sa.Column('user_id', sa.Uuid(), nullable=False),
    sa.Column('apns_token', sa.String(length=255), nullable=False),
    sa.Column('platform', postgresql.ENUM(name='platform', create_type=False), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.ForeignKeyConstraint(['user_id'], ['users.id'], name=op.f('fk_devices_user_id_users'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_devices')),
    sa.UniqueConstraint('apns_token', name=op.f('uq_devices_apns_token'))
    )
    op.create_index(op.f('ix_devices_user_id'), 'devices', ['user_id'], unique=False)
    op.execute('ALTER TABLE devices ENABLE ROW LEVEL SECURITY')
    user_role.create(op.get_bind())
    op.add_column('users', sa.Column('role', postgresql.ENUM(name='user_role', create_type=False), server_default='user', nullable=False))
    op.add_column('wellbeing_checks', sa.Column('report_id', sa.Uuid(), nullable=True))
    op.create_foreign_key(op.f('fk_wellbeing_checks_report_id_emergency_reports'), 'wellbeing_checks', 'emergency_reports',
                          ['report_id'], ['id'], ondelete='SET NULL')
    op.add_column('circle_invitations', sa.Column('token', sa.String(length=64), nullable=False,
                                                  server_default=sa.text("encode(gen_random_bytes(24), 'hex')")))
    op.alter_column('circle_invitations', 'token', server_default=None)
    op.create_unique_constraint(op.f('uq_circle_invitations_token'), 'circle_invitations', ['token'])
    op.add_column('circles', sa.Column('name', sa.String(length=80), server_default='Familia', nullable=False))
    op.alter_column('circles', 'name', server_default=None)
    op.add_column('circles', sa.Column('created_by', sa.Uuid(), nullable=True))
    op.create_foreign_key(op.f('fk_circles_created_by_users'), 'circles', 'users', ['created_by'], ['id'], ondelete='SET NULL')
    op.execute("UPDATE circles c SET created_by = m.user_id FROM circle_members m WHERE m.circle_id = c.id AND m.role = 'admin'")
