# A named area of life within an organization. Its weight influences the
# importance of tasks assigned to it later.
class Area < ApplicationRecord
  RETENTION_PERIOD = 30.days

  belongs_to :organization
  belongs_to :merged_into, class_name: "Area", optional: true

  normalizes :name, with: ->(name) { name.strip }

  validates :name, presence: true, length: { maximum: 100 },
    uniqueness: { scope: :organization_id, case_sensitive: false }
  validates :weight, presence: true, numericality: { greater_than_or_equal_to: 1, less_than_or_equal_to: 10 }
  validates :organization, presence: true
  validates :code, presence: true, uniqueness: { scope: :organization_id }
  validates :color, format: { with: /\A#[0-9A-Fa-f]{6}\z/ }, allow_blank: true
  validates :icon, length: { maximum: 50 }, allow_blank: true

  before_validation :assign_code, on: :create

  alias_attribute :area_id, :code
  alias_attribute :area_code, :code
  alias_attribute :identifier, :code
  alias_attribute :reference, :code
  alias_attribute :public_id, :code

  scope :active, -> { where(archived_at: nil, deleted_at: nil) }
  scope :archived, -> { where.not(archived_at: nil).where(deleted_at: nil) }
  scope :deleted, -> { where.not(deleted_at: nil) }

  def assign_code
    return if code.present?

    last_number = self.class.where(organization_id: organization_id).pluck(:code).filter_map do |value|
      value.to_s[/\AA(\d+)\z/, 1]&.to_i
    end.max
    self.code = format("A%03d", (last_number || 0) + 1)
  end

  def archived?
    archived_at.present?
  end

  def active?
    !archived? && !deleted?
  end

  def deleted?
    deleted_at.present?
  end

  def merged?
    merged_into_id.present?
  end

  def restorable_deleted?
    deleted? && deleted_at >= RETENTION_PERIOD.ago
  end

  def purgable?
    deleted?
  end

  def archive!
    update!(archived_at: (archived_at || Time.current)) unless archived?
  end

  def unarchive!
    update!(archived_at: nil) if archived?
  end

  def restore_archived!
    raise ArgumentError, "area is not archived" unless archived?

    update!(archived_at: nil)
  end

  def soft_delete!
    update!(deleted_at: Time.current) unless deleted?
  end
  alias delete! soft_delete!

  def restore_deleted!
    raise ArgumentError, "area is not deleted" unless deleted?
    raise ArgumentError, "area is outside the recovery period" unless restorable_deleted?

    update!(deleted_at: nil)
  end

  def purge!
    raise ArgumentError, "area is not deleted" unless deleted?

    really_destroy!
  end

  def duplicate(include: [])
    self.class.create!(
      organization: organization,
      name: "Copy of #{name}",
      description: description,
      color: color,
      icon: icon,
      weight: weight
    )
  end

  def self.merge!(target:, sources:)
    raise ArgumentError, "target is required" unless target
    raise ArgumentError, "sources are required" if sources.blank?

    ActiveRecord::Base.transaction do
      sources.each do |source|
        next if source.id == target.id

        source.update!(deleted_at: Time.current, merged_into_id: target.id)
      end
    end
    target.reload
  end
end
