class CreateSessions < ActiveRecord::Migration[8.1]
  def change
    create_table :sessions do |t|
      t.references :user, null: false, foreign_key: true
      t.string :token_digest, null: false
      t.string :user_agent
      t.string :ip_address
      t.datetime :created_at, null: false, default: -> { "CURRENT_TIMESTAMP" }
      t.datetime :last_activity_at, null: false, default: -> { "CURRENT_TIMESTAMP" }
      t.datetime :expires_at, null: false
      t.datetime :revoked_at

      t.index :token_digest, unique: true
      t.index [ :user_id, :revoked_at ]
      t.index :expires_at
    end
  end
end
