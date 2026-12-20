class UserRole < ApplicationRecord
  belongs_to :user
  belongs_to :role
  belongs_to :scope, polymorphic: true, optional: true

  validates :user_id, uniqueness: { scope: [ :role_id, :scope_type, :scope_id ] }
end
