class CreateAreas < ActiveRecord::Migration[8.1]
  def change
    create_table :areas do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :restrict }
      t.string :name, null: false
      t.text :description
      t.decimal :weight, precision: 8, scale: 2, null: false, default: 1
      t.timestamps
      t.datetime :deleted_at
    end

    safety_assured { add_index :areas, :deleted_at }

    safety_assured do
      add_check_constraint :areas, "char_length(name::text) >= 1 AND char_length(name::text) <= 100 AND name::text ~ '[^[:space:]]'::text", name: "areas_name_length"
      add_check_constraint :areas, "weight > 0", name: "areas_weight_positive"
    end
  end
end
