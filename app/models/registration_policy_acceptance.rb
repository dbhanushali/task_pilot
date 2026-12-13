class RegistrationPolicyAcceptance < ApplicationRecord
  belongs_to :user
  belongs_to :registration_policy_publication

  attr_readonly :user_id, :registration_policy_publication_id, :kind, :document_version, :accepted_at

  validates :kind, inclusion: { in: %w[terms privacy] }
  validates :document_version, :accepted_at, presence: true
end
