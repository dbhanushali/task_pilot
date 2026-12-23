class RemoveExpandedFieldsFromAreas < ActiveRecord::Migration[7.0]
  def change
    safety_assured do
      remove_column :areas, :status, :string
      remove_column :areas, :purpose, :text
      remove_column :areas, :vision, :text
      remove_column :areas, :success_criteria, :text
      remove_column :areas, :tags, :string, array: true
      remove_column :areas, :start_date, :date
    end
  end
end
