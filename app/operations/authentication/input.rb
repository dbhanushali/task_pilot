module Authentication
  class Input
    FIELDS = %w[email password].freeze

    attr_reader :email, :password, :errors

    def initialize(attributes)
      @errors = {}
      unless attributes.is_a?(Hash) && attributes.keys.map(&:to_s).sort == FIELDS.sort
        @errors[:input] = :invalid_keys
        return
      end

      values = attributes.transform_keys(&:to_s)
      @email = email_address(values["email"])
      @password = password_value(values["password"])
    end

    def valid?
      errors.empty?
    end

    private

    def email_address(value)
      result = TaskPilot::Identity::EmailAddress.parse(value)
      @errors[:email] = result.error if result.error
      result.address
    end

    def password_value(value)
      unless value.is_a?(String) && value.valid_encoding? &&
          (value.encoding == Encoding::UTF_8 || value.ascii_only?)
        @errors[:password] = :invalid_format
        return
      end

      if value.blank?
        @errors[:password] = :required
      elsif value.length > Registration::Input::MAX_PASSWORD_LENGTH
        @errors[:password] = :too_long
      elsif value.include?("\0")
        @errors[:password] = :invalid_format
      else
        return value
      end
      nil
    end
  end
end
