class AddRegistrationPendingToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :registration_pending, :boolean, default: false, null: false
  end
end
