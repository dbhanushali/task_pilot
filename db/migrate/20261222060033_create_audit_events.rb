class CreateAuditEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :audit_events do |t|
      t.references :actor, null: true, foreign_key: { to_table: :users }
      t.references :target_user, null: true, foreign_key: { to_table: :users }
      t.references :organization, null: true, foreign_key: true
      t.string :action, null: false
      t.string :result, null: false, default: "success"
      t.string :category, null: false, default: "security"
      t.jsonb :metadata, null: false, default: {}
      t.string :request_id
      t.string :ip_address
      t.string :user_agent
      t.datetime :occurred_at, null: false
      t.datetime :expires_at, null: false

      t.timestamps
    end

    add_index :audit_events, [ :target_user_id, :occurred_at ]
    add_index :audit_events, [ :actor_id, :occurred_at ]
    add_index :audit_events, :expires_at
    add_index :audit_events, :action
  end
end
