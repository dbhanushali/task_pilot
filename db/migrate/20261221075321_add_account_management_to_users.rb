class AddAccountManagementToUsers < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_column :users, :deactivated_at, :datetime
    add_column :users, :suspended_at, :datetime
    add_column :users, :suspended_by_id, :bigint
    add_index :users, :suspended_by_id, algorithm: :concurrently
    add_column :users, :deletion_requested_at, :datetime
    add_column :users, :deletion_scheduled_at, :datetime
    add_column :users, :deletion_confirmed_at, :datetime
    add_column :users, :deletion_cancelled_at, :datetime
    add_column :users, :deletion_reason, :text
  end
end
