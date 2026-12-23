# frozen_string_literal: true

class AddCurrentOrganizationToUsers < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_column :users, :current_organization_id, :bigint
    add_index :users, :current_organization_id, algorithm: :concurrently
  end
end
