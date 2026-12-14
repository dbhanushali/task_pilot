class RegistrationRetirementJob < ApplicationJob
  def perform(limit = Registration::Retirement::BATCH_SIZE)
    Registration::Retirement.retire_expired(limit: limit)
  end
end
