# Global identity. One row per canonical email, independent of any organization.
# Privileges live on memberships so a user never holds a global admin grant.
class User < ApplicationRecord
  devise :database_authenticatable, :registerable, :confirmable, :rememberable
  # Compatibility for callers using the pre-Devise attribute names.
  alias_attribute :password_digest, :encrypted_password
  alias_attribute :email_verified_at, :confirmed_at

  # The transactional delivery record owns the only confirmation proof.
  skip_callback :create, :before, :generate_confirmation_token
  before_create :skip_confirmation_notification!
  private_class_method :confirm_by_token, :send_confirmation_instructions

  RETIRED_REGISTRATION_DOMAIN = TaskPilot::Identity::EmailAddress::RETIRED_DOMAIN

  has_many :memberships, dependent: :restrict_with_exception, inverse_of: :user
  has_many :organizations, through: :memberships
  has_many :registration_deliveries, dependent: :restrict_with_exception
  has_many :registration_policy_acceptances, dependent: :restrict_with_exception

  normalizes :name, with: ->(name) { name.strip }
  normalizes :email, with: ->(email) { email.strip }

  validates :name, presence: true, length: { maximum: 100 }
  validates :email,
    presence: true,
    length: { maximum: TaskPilot::Identity::EmailAddress::MAX_LENGTH },
    format: { with: TaskPilot::Identity::EmailAddress::FORMAT }
  validates :email, uniqueness: { case_sensitive: false }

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
    super && !registration_pending? && !registration_retired? && encrypted_password.present?
  end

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
end
