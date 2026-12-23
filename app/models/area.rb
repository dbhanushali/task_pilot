# A named area of life within an organization. Its weight influences the
# importance of tasks assigned to it later.
class Area < ApplicationRecord
  belongs_to :organization

  normalizes :name, with: ->(name) { name.strip }

  validates :name, presence: true, length: { maximum: 100 }
  validates :weight, presence: true, numericality: { greater_than: 0 }
  validates :organization, presence: true
end
