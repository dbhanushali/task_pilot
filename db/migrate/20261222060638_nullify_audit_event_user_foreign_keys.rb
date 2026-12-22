class NullifyAuditEventUserForeignKeys < ActiveRecord::Migration[8.1]
  def change
    remove_foreign_key :audit_events, column: :actor_id
    remove_foreign_key :audit_events, column: :target_user_id

    add_foreign_key :audit_events, :users, column: :actor_id, on_delete: :nullify, validate: false
    add_foreign_key :audit_events, :users, column: :target_user_id, on_delete: :nullify, validate: false
  end
end
