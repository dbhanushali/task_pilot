# Global identity. One row per canonical email, independent of any organization.
# Privileges live on memberships so a user never holds a global admin grant.
class User < ApplicationRecord
  RETIRED_REGISTRATION_DOMAIN = TaskPilot::Identity::EmailAddress::RETIRED_DOMAIN

  has_many :memberships, dependent: :restrict_with_exception, inverse_of: :user
  has_many :organizations, through: :memberships

  normalizes :name, with: ->(name) { name.strip }
  normalizes :email, with: ->(email) { email.strip }

  validates :name, presence: true, length: { maximum: 100 }
  validates :email,
    presence: true,
    length: { maximum: TaskPilot::Identity::EmailAddress::MAX_LENGTH },
    format: { with: TaskPilot::Identity::EmailAddress::FORMAT }
  validates :email, uniqueness: { case_sensitive: false }
end
