# Global identity. One row per canonical email, independent of any organization.
# Privileges live on memberships so a user never holds a global admin grant.
class User < ApplicationRecord
  extend FriendlyId
  friendly_id :name, use: %i[slugged finders]

  devise :database_authenticatable, :registerable, :confirmable, :rememberable, :recoverable
  # Compatibility for callers using the pre-Devise attribute names.
  alias_attribute :password_digest, :encrypted_password
  alias_attribute :email_verified_at, :confirmed_at

  # The transactional delivery record owns the only confirmation proof.
  skip_callback :create, :before, :generate_confirmation_token
  before_create :skip_confirmation_notification!
  private_class_method :confirm_by_token, :send_confirmation_instructions

  RETIRED_REGISTRATION_DOMAIN = TaskPilot::Identity::EmailAddress::RETIRED_DOMAIN

  AUTHENTICATION_LOCKOUT_THRESHOLD = 5
  AUTHENTICATION_LOCKOUT_DURATION = 15.minutes
  MAX_FAILED_ATTEMPTS = AUTHENTICATION_LOCKOUT_THRESHOLD
  LOCKOUT_DURATION = AUTHENTICATION_LOCKOUT_DURATION
  UNLOCK_IN = AUTHENTICATION_LOCKOUT_DURATION

  has_many :memberships, dependent: :restrict_with_exception, inverse_of: :user
  has_many :organizations, through: :memberships
  belongs_to :current_organization, class_name: "Organization", optional: true, foreign_key: :current_organization_id
  has_many :registration_deliveries, dependent: :restrict_with_exception
  has_many :registration_policy_acceptances, dependent: :restrict_with_exception
  has_many :sessions, dependent: :destroy, class_name: "Session", inverse_of: :user
  has_many :user_roles, dependent: :destroy, inverse_of: :user
  has_many :roles, through: :user_roles
  belongs_to :suspended_by, class_name: "User", optional: true

  after_create_commit :assign_default_user_role

  normalizes :name, with: ->(name) { name.strip }
  normalizes :email, with: ->(email) { email.strip }

  validates :name, presence: true, length: { maximum: 100 }
  validates :email,
    presence: true,
    length: { maximum: TaskPilot::Identity::EmailAddress::MAX_LENGTH },
    format: { with: TaskPilot::Identity::EmailAddress::FORMAT }
  validates :email, uniqueness: { case_sensitive: false }

  validate :password_not_compromised, if: :password_present?

  def password_present?
    password.present?
  end

  def password_not_compromised
    return unless TaskPilot::CompromisedPassword.compromised?(password)

    errors.add(:password, "is too common or compromised")
  end

  # Signup and Devise's resend both enqueue inside the caller's transaction.
  def send_confirmation_instructions
    RegistrationDelivery.issue!(user: self, kind: "verification")
  end

  # Devise calls password_digest(plaintext) from its password writer. Existing
  # records also expose a zero-argument reader for the stored digest.
  def password_digest(plaintext = nil)
    return encrypted_password if plaintext.nil?

    Registration::PasswordDigest.create(plaintext)
  end

  def valid_password?(password)
    Registration::PasswordDigest.matches?(encrypted_password, password)
  end

  def active_for_authentication?
    super && !registration_pending? && !registration_retired? && encrypted_password.present? && !suspended? && !deactivated?
  end

  def access_locked?(now = Time.current)
    return true if locked_until.present? && locked_until > now
    locked_at.present? && (locked_at + AUTHENTICATION_LOCKOUT_DURATION) > now
  end
  alias locked? access_locked?
  alias account_locked? access_locked?

  def record_failed_login!(now = Time.current)
    with_lock do
      reload
      self.failed_attempts = failed_attempts.to_i + 1
      self.failed_login_attempts = failed_attempts
      if failed_attempts >= AUTHENTICATION_LOCKOUT_THRESHOLD
        self.locked_at = now
        self.locked_until = now + AUTHENTICATION_LOCKOUT_DURATION
      end
      save!
    end
    self
  end

  def reset_failed_logins!(now = Time.current)
    with_lock do
      update!(failed_attempts: 0, failed_login_attempts: 0, locked_at: nil, locked_until: nil)
    end
    self
  end
  alias unlock_access! reset_failed_logins!
  alias lock_access! record_failed_login!

  # The pending lifetime is measured from the committed signup, so a resend or
  # a fresh token never extends how long an unverified claim holds an address.
  def registration_pending_deadline
    created_at + Rails.configuration.x.registration.pending_lifetime_seconds.seconds if created_at
  end

  def registration_pending_expired?(time = Time.current)
    registration_pending? && created_at.present? && time >= registration_pending_deadline
  end

  def registration_retired?
    registration_retired_at.present?
  end

  def has_role?(name, scope: nil)
    scope_type = scope&.class&.name
    scope_id = scope&.id
    user_roles.joins(:role).where(roles: { name: name }, scope_type: scope_type, scope_id: scope_id).exists?
  end

  def has_permission?(name, scope: nil)
    scope_type = scope&.class&.name
    scope_id = scope&.id
    user_roles.joins(role: :permissions).where(scope_type: scope_type, scope_id: scope_id, permissions: { name: name }).exists?
  end

  ACCOUNT_DELETION_GRACE_PERIOD = 30.days

  def admin?
    has_role?("admin") || super_admin?
  end

  def account_status
    return "pending" if registration_pending?
    return "locked" if access_locked?
    return "suspended" if suspended_at.present?
    return "deactivated" if deactivated_at.present?
    return "deletion_requested" if deletion_requested_at.present? && deletion_confirmed_at.blank?

    "active"
  end

  def pending?
    registration_pending?
  end

  def active?
    account_status == "active"
  end

  def status
    account_status
  end

  def locked?
    access_locked?
  end

  def suspended?
    suspended_at.present?
  end

  def deactivated?
    deactivated_at.present?
  end

  def deletion_requested?
    deletion_requested_at.present? && deletion_confirmed_at.blank?
  end

  def deletion_scheduled?
    deletion_scheduled_at.present? && deletion_cancelled_at.blank? && deletion_confirmed_at.blank?
  end

  def deactivate!
    transaction do
      update!(deactivated_at: Time.current)
      sessions.update_all(revoked_at: Time.current)
    end
  end

  def reactivate!
    raise ArgumentError, "account is not deactivated" unless deactivated?
    raise ArgumentError, "account is suspended" if suspended?

    update!(deactivated_at: nil)
  end

  def suspend!(by:, reason: nil)
    transaction do
      update!(
        suspended_at: Time.current,
        suspended_by: by,
        deletion_reason: reason
      )
      sessions.update_all(revoked_at: Time.current)
    end
  end

  def restore!
    raise ArgumentError, "account is not suspended" unless suspended?

    update!(suspended_at: nil, suspended_by_id: nil)
  end

  def request_deletion!(password:, reason: nil)
    raise ArgumentError, "invalid password" unless valid_password?(password)

    transaction do
      update!(
        deletion_requested_at: Time.current,
        deletion_scheduled_at: Time.current + ACCOUNT_DELETION_GRACE_PERIOD,
        deletion_reason: reason,
        deletion_cancelled_at: nil,
        deletion_confirmed_at: nil
      )
    end
  end

  def confirm_deletion!(password:)
    raise ArgumentError, "invalid password" unless valid_password?(password)
    raise ArgumentError, "deletion is not requested" unless deletion_requested?

    update!(deletion_confirmed_at: Time.current)
  end

  def cancel_deletion!
    raise ArgumentError, "deletion is not requested" unless deletion_requested? || deletion_scheduled?

    update!(
      deletion_cancelled_at: Time.current,
      deletion_requested_at: nil,
      deletion_scheduled_at: nil,
      deletion_confirmed_at: nil
    )
  end

  def purge_account!
    raise ArgumentError, "deletion is not confirmed" unless deletion_confirmed_at.present?

    transaction do
      sessions.delete_all
      user_roles.delete_all
      memberships.delete_all
      registration_deliveries.delete_all
      registration_policy_acceptances.delete_all
      really_destroy!
    end
  end


  def super_admin?
    has_role?("super_admin")
  end

  def accessible_organizations
    return Organization.all if super_admin?

    organizations
  end
  alias available_organizations accessible_organizations
  alias current_organizations accessible_organizations

  def default_organization
    accessible_organizations.last
  end

  def current_organization
    persisted_id = read_attribute(:current_organization_id)
    persisted = Organization.find_by(id: persisted_id) if persisted_id.present?
    return persisted if persisted && (super_admin? || organizations.exists?(id: persisted.id))

    default_organization
  end
  alias current_org current_organization

  def current_organization_id
    current_organization&.id
  end

  def can_access_organization?(organization)
    return false unless organization
    return true if super_admin?

    organizations.exists?(id: organization.id)
  end
  alias can_access_org? can_access_organization?

  def switch_current_organization!(organization)
    organization = organization.is_a?(Organization) ? organization : Organization.find(organization)
    raise ArgumentError, "organization is not accessible" unless can_access_organization?(organization)

    update!(current_organization_id: organization.id)
  end
  alias switch_current_org! switch_current_organization!

  private

  def assign_default_user_role
    role = Role.ensure_user_default!
    user_roles.create!(role: role)
  end
end
