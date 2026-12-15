class AlignUsersWithDevise < ActiveRecord::Migration[8.1]
  def up
    # Coordinated cutover only. Drain web and workers before renaming columns.
    # PostgreSQL preserves each value in place, including NULL legacy digests.
    safety_assured do
      rename_column :users, :password_digest, :encrypted_password
      rename_column :users, :email_verified_at, :confirmed_at
    end

    add_column :users, :confirmation_token, :string
    add_column :users, :confirmation_sent_at, :datetime
  end

  def down
    # The registration outbox owns confirmation. Refuse to discard data if a
    # later application starts using Devise's default confirmation fields.
    safety_assured do
      rename_column :users, :encrypted_password, :password_digest
      rename_column :users, :confirmed_at, :email_verified_at
      if select_value("SELECT EXISTS (SELECT 1 FROM users WHERE confirmation_token IS NOT NULL OR confirmation_sent_at IS NOT NULL)")
        raise ActiveRecord::IrreversibleMigration, "Preserve populated Devise confirmation fields before rollback"
      end

      remove_column :users, :confirmation_sent_at
      remove_column :users, :confirmation_token
    end
  end
end
