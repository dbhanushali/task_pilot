class AddLifecycleToAreas < ActiveRecord::Migration[8.1]
  def change
    add_column :areas, :archived_at, :datetime
    add_column :areas, :merged_into_id, :bigint
    safety_assured { add_index :areas, :archived_at }
    safety_assured { add_index :areas, :merged_into_id }
    safety_assured { add_foreign_key :areas, :areas, column: :merged_into_id, on_delete: :nullify }
  end
end
