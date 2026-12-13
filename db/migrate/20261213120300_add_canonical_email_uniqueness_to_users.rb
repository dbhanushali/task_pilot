class AddCanonicalEmailUniquenessToUsers < ActiveRecord::Migration[8.1]
  # Keep this expression equivalent to TaskPilot::Identity::EmailUniqueness::CANONICAL_SQL.
  CANONICAL_EMAIL = "lower(regexp_replace(email, '^[[:space:]]+|[[:space:]]+$', '', 'g'))"

  def up
    # Detect legacy collisions first and abort with counts only. No data is
    # merged, rewritten, or deleted by this migration.
    TaskPilot::Identity::EmailUniqueness.verify!(connection)

    # The users table is created by this migration series and the precheck
    # above proved it holds no null or colliding rows, so these locks are
    # metadata-only or instant. Keeping one transaction is safer than a
    # concurrent build here, and the table is empty at first deployment.
    safety_assured do
      change_column_null :users, :name, false
      change_column_null :users, :email, false
      add_index :users, CANONICAL_EMAIL, unique: true, name: "index_users_on_canonical_email"
      add_check_constraint :users,
        "char_length(#{CANONICAL_EMAIL}) BETWEEN 3 AND #{TaskPilot::Identity::EmailAddress::MAX_LENGTH}",
        name: "users_email_length"
    end
  end

  def down
    safety_assured do
      remove_check_constraint :users, name: "users_email_length"
      remove_index :users, name: "index_users_on_canonical_email"
    end
  end
end
