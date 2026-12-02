"""unify medical profiles

Dependent profiles had the same columns as medical_profiles and their
contacts the same columns as emergency_contacts. Both now live in one
table each: a profile with a null relationship is the owner's own.
Ids are kept, so the dependent ids the app has cached stay valid.
Drops qr_token, which nothing reads.

Revision ID: 0013
Revises: 0012
Create Date: 2026-12-01 20:00:00
"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql


revision = '0013'
down_revision = '0012'
branch_labels = None
depends_on = None

blood_type = postgresql.ENUM('A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-', name='blood_type', create_type=False)
PROFILE_COLUMNS = 'full_name, date_of_birth, blood_type, allergies, conditions, medications, created_at, updated_at'
QR_TOKEN = sa.text("encode(gen_random_bytes(24), 'hex')")


def upgrade():
    op.execute("SET LOCAL lock_timeout = '5s'")

    # medical_profiles: keyed by its own id, owned by owner_id
    op.add_column('medical_profiles', sa.Column('id', sa.Uuid(), server_default=sa.text('gen_random_uuid()'), nullable=False))
    op.add_column('medical_profiles', sa.Column('relationship', sa.String(length=60), nullable=True))
    op.add_column('medical_profiles', sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False))
    op.execute('UPDATE medical_profiles SET created_at = updated_at')
    op.alter_column('medical_profiles', 'user_id', new_column_name='owner_id')
    op.execute('ALTER TABLE medical_profiles RENAME CONSTRAINT fk_medical_profiles_user_id_users TO fk_medical_profiles_owner_id_users')
    op.drop_constraint('pk_medical_profiles', 'medical_profiles', type_='primary')
    op.create_primary_key('pk_medical_profiles', 'medical_profiles', ['id'])
    op.create_index(op.f('ix_medical_profiles_owner_id'), 'medical_profiles', ['owner_id'])
    op.create_index('uq_medical_profiles_own', 'medical_profiles', ['owner_id'], unique=True,
                    postgresql_where=sa.text('relationship IS NULL'))
    op.drop_constraint('uq_medical_profiles_qr_token', 'medical_profiles', type_='unique')
    op.drop_column('medical_profiles', 'qr_token')
    op.execute(f'INSERT INTO medical_profiles (id, owner_id, relationship, {PROFILE_COLUMNS}) '
               f'SELECT id, owner_id, relationship, {PROFILE_COLUMNS} FROM dependent_profiles')

    # emergency_contacts: point at the profile instead of the user
    op.add_column('emergency_contacts', sa.Column('profile_id', sa.Uuid(), nullable=True))
    op.execute('UPDATE emergency_contacts c SET profile_id = p.id FROM medical_profiles p '
               'WHERE p.owner_id = c.user_id AND p.relationship IS NULL')
    # Contacts of a user with no profile were never shown by the API
    op.execute('DELETE FROM emergency_contacts WHERE profile_id IS NULL')
    op.drop_index(op.f('ix_emergency_contacts_user_id'), table_name='emergency_contacts')
    op.drop_constraint('fk_emergency_contacts_user_id_users', 'emergency_contacts', type_='foreignkey')
    op.drop_column('emergency_contacts', 'user_id')
    op.execute('INSERT INTO emergency_contacts (id, profile_id, name, relationship, phone, position) '
               'SELECT id, dependent_id, name, relationship, phone, position FROM dependent_contacts')
    op.alter_column('emergency_contacts', 'profile_id', nullable=False)
    op.create_foreign_key(op.f('fk_emergency_contacts_profile_id_medical_profiles'), 'emergency_contacts',
                          'medical_profiles', ['profile_id'], ['id'], ondelete='CASCADE')
    op.create_index(op.f('ix_emergency_contacts_profile_id'), 'emergency_contacts', ['profile_id'])

    op.drop_table('dependent_contacts')
    op.drop_table('dependent_profiles')


def downgrade():
    op.create_table('dependent_profiles',
    sa.Column('id', sa.Uuid(), server_default=sa.text('gen_random_uuid()'), nullable=False),
    sa.Column('owner_id', sa.Uuid(), nullable=False),
    sa.Column('relationship', sa.String(length=60), nullable=False),
    sa.Column('full_name', sa.String(length=120), nullable=False),
    sa.Column('date_of_birth', sa.Date(), nullable=True),
    sa.Column('blood_type', blood_type, nullable=True),
    sa.Column('allergies', sa.LargeBinary(), nullable=True),
    sa.Column('conditions', sa.LargeBinary(), nullable=True),
    sa.Column('medications', sa.LargeBinary(), nullable=True),
    sa.Column('qr_token', sa.String(length=64), server_default=QR_TOKEN, nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.ForeignKeyConstraint(['owner_id'], ['users.id'], name=op.f('fk_dependent_profiles_owner_id_users'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_dependent_profiles')),
    sa.UniqueConstraint('qr_token', name=op.f('uq_dependent_profiles_qr_token'))
    )
    op.create_index(op.f('ix_dependent_profiles_owner_id'), 'dependent_profiles', ['owner_id'], unique=False)
    op.create_table('dependent_contacts',
    sa.Column('id', sa.Uuid(), server_default=sa.text('gen_random_uuid()'), nullable=False),
    sa.Column('dependent_id', sa.Uuid(), nullable=False),
    sa.Column('name', sa.String(length=120), nullable=False),
    sa.Column('relationship', sa.String(length=60), nullable=True),
    sa.Column('phone', sa.String(length=20), nullable=False),
    sa.Column('position', sa.Integer(), server_default='0', nullable=False),
    sa.ForeignKeyConstraint(['dependent_id'], ['dependent_profiles.id'], name=op.f('fk_dependent_contacts_dependent_id_dependent_profiles'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_dependent_contacts'))
    )
    op.create_index(op.f('ix_dependent_contacts_dependent_id'), 'dependent_contacts', ['dependent_id'], unique=False)
    op.execute('ALTER TABLE dependent_profiles ENABLE ROW LEVEL SECURITY')
    op.execute('ALTER TABLE dependent_contacts ENABLE ROW LEVEL SECURITY')

    op.execute(f'INSERT INTO dependent_profiles (id, owner_id, relationship, {PROFILE_COLUMNS}) '
               f'SELECT id, owner_id, relationship, {PROFILE_COLUMNS} FROM medical_profiles WHERE relationship IS NOT NULL')
    op.execute('INSERT INTO dependent_contacts (id, dependent_id, name, relationship, phone, position) '
               'SELECT c.id, c.profile_id, c.name, c.relationship, c.phone, c.position FROM emergency_contacts c '
               'JOIN medical_profiles p ON p.id = c.profile_id WHERE p.relationship IS NOT NULL')

    op.add_column('emergency_contacts', sa.Column('user_id', sa.Uuid(), nullable=True))
    op.execute('UPDATE emergency_contacts c SET user_id = p.owner_id FROM medical_profiles p '
               'WHERE p.id = c.profile_id AND p.relationship IS NULL')
    op.execute('DELETE FROM emergency_contacts WHERE user_id IS NULL')
    op.alter_column('emergency_contacts', 'user_id', nullable=False)
    op.create_foreign_key(op.f('fk_emergency_contacts_user_id_users'), 'emergency_contacts', 'users',
                          ['user_id'], ['id'], ondelete='CASCADE')
    op.create_index(op.f('ix_emergency_contacts_user_id'), 'emergency_contacts', ['user_id'])
    op.drop_index(op.f('ix_emergency_contacts_profile_id'), table_name='emergency_contacts')
    op.drop_constraint('fk_emergency_contacts_profile_id_medical_profiles', 'emergency_contacts', type_='foreignkey')
    op.drop_column('emergency_contacts', 'profile_id')

    op.execute('DELETE FROM medical_profiles WHERE relationship IS NOT NULL')
    op.add_column('medical_profiles', sa.Column('qr_token', sa.String(length=64), server_default=QR_TOKEN, nullable=False))
    op.create_unique_constraint(op.f('uq_medical_profiles_qr_token'), 'medical_profiles', ['qr_token'])
    op.drop_index('uq_medical_profiles_own', table_name='medical_profiles')
    op.drop_index(op.f('ix_medical_profiles_owner_id'), table_name='medical_profiles')
    op.drop_constraint('pk_medical_profiles', 'medical_profiles', type_='primary')
    op.execute('ALTER TABLE medical_profiles RENAME CONSTRAINT fk_medical_profiles_owner_id_users TO fk_medical_profiles_user_id_users')
    op.alter_column('medical_profiles', 'owner_id', new_column_name='user_id')
    op.create_primary_key('pk_medical_profiles', 'medical_profiles', ['user_id'])
    op.drop_column('medical_profiles', 'created_at')
    op.drop_column('medical_profiles', 'relationship')
    op.drop_column('medical_profiles', 'id')
