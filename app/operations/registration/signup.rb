module Registration
  class Signup
    Result = Data.define(:status, :errors)
    EMPTY_ERRORS = {}.freeze
    ACCEPTED = Result.new(status: :accepted, errors: EMPTY_ERRORS)
    CANONICAL_EMAIL_INDEX = "index_users_on_canonical_email"

    def self.call(attributes, revision:)
      return Result.new(status: :delivery_unavailable, errors: EMPTY_ERRORS) unless Readiness.delivery_ready?

      input = Input.new(attributes)
      return Result.new(status: :invalid, errors: input.errors) unless input.errors.empty?

      User.transaction(requires_new: true) do
        # Check before the identity write so stale or missing documents are
        # reported the same way for a new address and an existing one.
        PolicyEvidence.current_publication!(revision)
        user = User.create!(name: input.name, email: input.email,
          password_digest: input.password_digest, registration_pending: true)
        organization = Organization.create!(name: input.organization_name)
        Membership.create!(user: user, organization: organization, role: "owner")
        PolicyEvidence.record!(user: user, input: input, revision: revision)
        RegistrationDelivery.issue!(user: user, kind: "verification")
        ACCEPTED
      end
    rescue PolicyEvidence::StalePublication
      Result.new(status: :stale_policy, errors: EMPTY_ERRORS)
    rescue RegistrationPolicyPublication::Unavailable
      Result.new(status: :policies_unavailable, errors: EMPTY_ERRORS)
    rescue ActiveRecord::RecordInvalid => error
      record = error.record
      raise unless record.is_a?(User) && record.errors.attribute_names == [ :email ] &&
        record.errors.of_kind?(:email, :taken)

      ACCEPTED
    rescue ActiveRecord::RecordNotUnique => error
      # The failed transaction or savepoint has already rolled back here.
      violation = error.cause
      raise unless violation.is_a?(PG::UniqueViolation) &&
        violation.result&.error_field(PG::Result::PG_DIAG_TABLE_NAME) == User.table_name &&
        violation.result.error_field(PG::Result::PG_DIAG_CONSTRAINT_NAME) == CANONICAL_EMAIL_INDEX

      ACCEPTED
    end
  end
end
