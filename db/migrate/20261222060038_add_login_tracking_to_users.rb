class AddLoginTrackingToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :last_login_at, :datetime
    add_column :users, :last_login_ip, :string
    add_column :users, :last_login_user_agent, :string
    add_column :users, :last_failed_login_at, :datetime
  end
end
