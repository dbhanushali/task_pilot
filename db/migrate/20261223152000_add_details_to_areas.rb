# frozen_string_literal: true

class AddDetailsToAreas < ActiveRecord::Migration[8.1]
  def change
    add_column :areas, :color, :string, limit: 20
    add_column :areas, :icon, :string, limit: 50
    add_column :areas, :status, :string, null: false, default: "active"
    add_column :areas, :purpose, :text
    add_column :areas, :vision, :text
    add_column :areas, :success_criteria, :text
    add_column :areas, :tags, :string, array: true, default: []
    add_column :areas, :start_date, :date

    safety_assured { add_check_constraint :areas, "status IN ('active', 'inactive', 'archived')", name: "areas_status_known" }
    safety_assured { add_check_constraint :areas, "color IS NULL OR color ~ '^#[0-9A-Fa-f]{6}$'", name: "areas_color_format" }
  end
end
