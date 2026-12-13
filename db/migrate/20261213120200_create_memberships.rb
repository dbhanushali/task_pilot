class CreateMemberships < ActiveRecord::Migration[8.1]
  def change
    create_table :memberships do |t|
      # The composite unique index below already serves the user lookup.
      t.references :user, null: false, index: false, foreign_key: { on_delete: :restrict }
      t.references :organization, null: false, foreign_key: { on_delete: :restrict }
      t.string :role, null: false
      t.timestamps
    end

    add_index :memberships, [ :user_id, :organization_id ], unique: true
    # Spelled without IN (...) so PostgreSQL stores and dumps the same text
    # whether the schema is built by migrations or loaded from db/schema.rb.
    add_check_constraint :memberships, "role = 'owner' OR role = 'member'", name: "memberships_role_known"
  end
end
