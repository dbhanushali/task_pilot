module Authentication
  class SignIn
    Result = Data.define(:status, :user, :errors)
    INVALID_CREDENTIALS = Result.new(status: :invalid_credentials, user: nil, errors: {}.freeze).freeze
    UNCONFIRMED = Result.new(status: :unconfirmed, user: nil, errors: {}.freeze).freeze
    DUMMY_DIGEST = "scrypt-v1$#{'0' * 32}$#{'0' * 64}".freeze

    def self.call(attributes)
      input = Input.new(attributes)
      return Result.new(status: :invalid_input, user: nil, errors: input.errors) unless input.valid?

      user = find_user(input.email)
      valid = if user&.encrypted_password.present?
        user.valid_password?(input.password)
      else
        Registration::PasswordDigest.matches?(DUMMY_DIGEST, input.password)
        false
      end
      return INVALID_CREDENTIALS unless valid
      return UNCONFIRMED if user && !user.confirmed?
      return INVALID_CREDENTIALS unless user.active_for_authentication?

      Result.new(status: :authenticated, user: user, errors: {}.freeze)
    end

    def self.find_user(email)
      expression = TaskPilot::Identity::EmailUniqueness::CANONICAL_SQL
      bind = ActiveRecord::Relation::QueryAttribute.new(
        "email", TaskPilot::Identity::EmailAddress.canonical(email), User.type_for_attribute("email")
      )
      User.where(Arel.sql(expression).eq(bind)).first
    end
    private_class_method :find_user
  end
end
