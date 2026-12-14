class AddRegistrationRetiredAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :registration_retired_at, :datetime
  end
end
