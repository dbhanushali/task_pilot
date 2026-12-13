# Joins a global user to an organization. Roles are scoped to one membership.
class Membership < ApplicationRecord
  ROLES = %w[owner member].freeze

  belongs_to :user
  belongs_to :organization

  validates :role, inclusion: { in: ROLES }
  validates :organization_id, uniqueness: { scope: :user_id }
end
