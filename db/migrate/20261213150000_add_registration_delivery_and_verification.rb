class AddRegistrationDeliveryAndVerification < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :email_verified_at, :datetime
    add_column :users, :registration_verification_failures, :integer, default: 0, null: false
    add_column :users, :registration_verification_window_at, :datetime

    create_table :registration_deliveries do |t|
      t.references :user, null: false, foreign_key: { on_delete: :restrict }
      t.string :email, null: false
      t.string :kind, null: false
      t.string :nonce, null: false
      t.datetime :expires_at, null: false
      t.datetime :available_at, null: false
      t.datetime :delivered_at
      t.datetime :revoked_at
      t.timestamps

      t.index :nonce, unique: true
      t.index :available_at, where: "delivered_at IS NULL AND revoked_at IS NULL", name: "index_registration_deliveries_ready"
      t.index :user_id, unique: true, where: "kind = 'welcome'", name: "index_registration_deliveries_one_welcome"
      t.index :user_id, unique: true, where: "kind = 'verification' AND revoked_at IS NULL",
        name: "index_registration_deliveries_live_verification"
      t.check_constraint "kind = 'verification' OR kind = 'welcome'", name: "registration_deliveries_kind_known"
    end
  end
end
