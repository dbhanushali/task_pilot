class AddSoftDeletesToAllTables < ActiveRecord::Migration[8.1]
  TABLES = %i[
    users
    organizations
    memberships
    sessions
    roles
    permissions
    role_permissions
    user_roles
    registration_deliveries
    registration_policy_publications
    registration_policy_acceptances
  ].freeze

  def up
    TABLES.each do |table|
      add_column table, :deleted_at, :datetime
      safety_assured { add_index table, :deleted_at }
    end

    # Allow a soft-deleted user's email to be reused by a new account.
    safety_assured do
      remove_index :users, :email, if_exists: true
      add_index :users, :email, unique: true, where: "deleted_at IS NULL", name: "index_users_on_email_active"
    end
  end

  def down
    safety_assured do
      remove_index :users, name: "index_users_on_email_active", if_exists: true
      add_index :users, :email, unique: true unless index_exists?(:users, :email, unique: true)
    end

    TABLES.each do |table|
      safety_assured { remove_index table, :deleted_at, if_exists: true }
      remove_column table, :deleted_at, if_exists: true
    end
  end
end
