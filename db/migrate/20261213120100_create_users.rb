class CreateUsers < ActiveRecord::Migration[8.1]
  def up
    # Never recreate a pre-existing table: legacy rows must survive this step.
    create_table :users, if_not_exists: true do |t|
      t.string :name, null: false
      t.string :email, null: false
      t.timestamps
    end

    add_check_constraint :users,
      "char_length(name) BETWEEN 1 AND 100 AND name ~ '[^[:space:]]'",
      name: "users_name_length"
  end

  def down
    # IF NOT EXISTS recorded no distinction between adopted and newly created tables.
    raise ActiveRecord::IrreversibleMigration,
      "Cannot safely drop users. Preserve the table and follow docs/deployment/ROLLBACK.md."
  end
end
