class CreateOrganizations < ActiveRecord::Migration[8.1]
  def change
    create_table :organizations do |t|
      t.string :name, null: false
      t.timestamps
    end

    add_check_constraint :organizations,
      "char_length(name) BETWEEN 1 AND 100 AND name ~ '[^[:space:]]'",
      name: "organizations_name_length"
  end
end
