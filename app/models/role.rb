class Role < ApplicationRecord
  has_many :role_permissions, dependent: :destroy
  has_many :permissions, through: :role_permissions
  has_many :user_roles, dependent: :destroy
  has_many :users, through: :user_roles

  validates :name, presence: true, uniqueness: true

  scope :system, -> { where(system: true) }

  DEFAULT_PERMISSIONS = {
    "user" => %w[dashboard:read sessions:manage profile:read profile:update],
    "admin" => %w[users:read users:update roles:read role_assignments:create role_assignments:destroy],
    "super_admin" => %w[roles:create roles:update roles:destroy permissions:manage]
  }.freeze

  def self.ensure_defaults!
    DEFAULT_PERMISSIONS.each do |role_name, permission_names|
      role = find_or_create_by!(name: role_name) do |record|
        record.system = true
        record.description = "#{role_name.titleize} role"
      end

      permission_names.each do |permission_name|
        resource, action = permission_name.split(":", 2)
        permission = Permission.find_or_create_by!(name: permission_name) do |record|
          record.resource = resource
          record.action = action
          record.description = "#{action.titleize} #{resource}"
        end
        role.grant(permission)
      end
    end
  end

  def self.ensure_user_default!
    ensure_defaults_for("user")
  end

  def self.ensure_defaults_for(role_name)
    permission_names = DEFAULT_PERMISSIONS.fetch(role_name)
    role = find_or_create_by!(name: role_name) do |record|
      record.system = true
      record.description = "#{role_name.titleize} role"
    end

    permission_names.each do |permission_name|
      resource, action = permission_name.split(":", 2)
      permission = Permission.find_or_create_by!(name: permission_name) do |record|
        record.resource = resource
        record.action = action
        record.description = "#{action.titleize} #{resource}"
      end
      role.grant(permission)
    end
    role
  end

  def grant(permission)
    permissions << permission unless permissions.include?(permission)
  end

  def revoke(permission)
    role_permissions.where(permission: permission).destroy_all
  end

  def has_permission?(name, scope_type = nil, scope_id = nil)
    permissions.exists?(name: name)
  end
end
