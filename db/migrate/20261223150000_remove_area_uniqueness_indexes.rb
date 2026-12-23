# frozen_string_literal: true

class RemoveAreaUniquenessIndexes < ActiveRecord::Migration[8.1]
  def up
    safety_assured { remove_index :areas, %i[organization_id code] } if ActiveRecord::Base.connection.indexes(:areas).any? { |index| index.columns == %w[organization_id code] }
    safety_assured { remove_index :areas, name: "index_areas_on_organization_id_and_lower_name" } if ActiveRecord::Base.connection.indexes(:areas).any? { |index| index.name == "index_areas_on_organization_id_and_lower_name" }
  end

  def down
    safety_assured { add_index :areas, %i[organization_id code], unique: true } unless ActiveRecord::Base.connection.indexes(:areas).any? { |index| index.columns == %w[organization_id code] }
    safety_assured { add_index :areas, "organization_id, lower(name)", unique: true, name: "index_areas_on_organization_id_and_lower_name" } unless ActiveRecord::Base.connection.indexes(:areas).any? { |index| index.name == "index_areas_on_organization_id_and_lower_name" }
  end
end
