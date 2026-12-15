class IndexUsersConfirmationToken < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :users, :confirmation_token, unique: true, algorithm: :concurrently,
      where: "confirmation_token IS NOT NULL"
  end
end
