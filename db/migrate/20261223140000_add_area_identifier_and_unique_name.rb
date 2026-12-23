# frozen_string_literal: true

class AddAreaIdentifierAndUniqueName < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_column :areas, :code, :string unless column_exists?(:areas, :code)

    safety_assured do
      execute <<~SQL
      WITH ranked AS (
        SELECT id,
               ROW_NUMBER() OVER (PARTITION BY organization_id ORDER BY id) AS sequence_number
        FROM areas
      )
      UPDATE areas
      SET code = 'A' || LPAD(ranked.sequence_number::text, 3, '0')
      FROM ranked
      WHERE areas.id = ranked.id
    SQL
    end

    safety_assured { execute "UPDATE areas SET name = BTRIM(name)" }
    safety_assured { change_column_null :areas, :code, false }

    safety_assured { add_index :areas, %i[organization_id code], unique: true unless index_exists?(:areas, %i[organization_id code]) }
    safety_assured { add_index :areas, "organization_id, lower(name)", unique: true, name: "index_areas_on_organization_id_and_lower_name" unless index_exists?(:areas, "organization_id, lower(name)", name: "index_areas_on_organization_id_and_lower_name") }
  end

  def down
    safety_assured { remove_index :areas, name: "index_areas_on_organization_id_and_lower_name" }
    safety_assured { remove_index :areas, %i[organization_id code] }
    remove_column :areas, :code
  end
end
