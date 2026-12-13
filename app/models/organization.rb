# A shared workspace. The display name is not an identifier and may repeat.
class Organization < ApplicationRecord
  has_many :memberships, dependent: :restrict_with_exception, inverse_of: :organization
  has_many :users, through: :memberships

  normalizes :name, with: ->(name) { name.strip }

  validates :name, presence: true, length: { maximum: 100 }
end
