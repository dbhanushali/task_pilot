class CreateAuthorizationTables < ActiveRecord::Migration[8.1]
  def change
    create_table :roles do |t|
      t.string :name, null: false
      t.text :description
      t.boolean :system, default: false, null: false
      t.timestamps
    end
    add_index :roles, :name, unique: true

    create_table :permissions do |t|
      t.string :name, null: false
      t.string :resource, null: false
      t.string :action, null: false
      t.text :description
      t.timestamps
    end
    add_index :permissions, :name, unique: true
    add_index :permissions, [ :resource, :action ], unique: true

    create_table :role_permissions do |t|
      t.references :role, null: false, foreign_key: { on_delete: :cascade }
      t.references :permission, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
    end
    add_index :role_permissions, [ :role_id, :permission_id ], unique: true

    create_table :user_roles do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.references :role, null: false, foreign_key: { on_delete: :cascade }
      t.string :scope_type
      t.bigint :scope_id
      t.timestamps
    end
    add_index :user_roles, [ :user_id, :role_id, :scope_type, :scope_id ], unique: true, name: "index_user_roles_unique"
  end
end
