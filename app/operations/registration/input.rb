module Registration
  class Input
    FIELDS = %w[name organization_name email password password_confirmation terms_accepted privacy_acknowledged].freeze
    MIN_PASSWORD_LENGTH = 15
    MAX_PASSWORD_LENGTH = 128

    attr_reader :name, :organization_name, :email, :errors

    def initialize(attributes)
      @errors = {}
      if attributes.is_a?(Hash)
        password = validate_attributes(attributes)
      else
        @errors[:input] = :invalid_type
      end
      @password_digest = PasswordDigest.create(password) if @errors.empty?
      @errors.freeze
    end

    def password_digest
      raise ArgumentError, "Registration input is invalid" unless errors.empty?

      @password_digest
    end

    def inspect
      "#<#{self.class.name}>"
    end

    def as_json(*)
      { "errors" => errors }
    end

    private

    def validate_attributes(attributes)
      names = attributes.keys.map(&:to_s)
      unless names.size == names.uniq.size && (names - FIELDS).empty?
        @errors[:input] = :invalid_keys
        return
      end

      values = attributes.symbolize_keys
      @name = display_name(values[:name], :name)
      @organization_name = display_name(values[:organization_name], :organization_name)
      @email = email_address(values[:email])

      password = password_value(values[:password], :password)
      confirmation = password_value(values[:password_confirmation], :password_confirmation)
      if password
        if password.length < MIN_PASSWORD_LENGTH
          @errors[:password] = :too_short
        elsif PasswordScreen.common?(password)
          @errors[:password] = :too_common
        end
      end
      @errors[:password_confirmation] = :mismatch if password && confirmation && password != confirmation

      %i[terms_accepted privacy_acknowledged].each do |field|
        if values[field].nil?
          @errors[field] = :required
        elsif !values[field].equal?(true)
          @errors[field] = :not_accepted
        end
      end
      password
    end

    def string(value, field)
      if value.nil?
        @errors[field] = :required
      elsif !value.is_a?(String)
        @errors[field] = :invalid_type
      elsif !value.valid_encoding? || (value.encoding != Encoding::UTF_8 && !value.ascii_only?)
        @errors[field] = :invalid_encoding
      elsif value.blank?
        @errors[field] = :blank
      else
        return value
      end
      nil
    end

    def display_name(value, field)
      value = string(value, field)
      return unless value

      cleaned = value.gsub(/\A[[:space:]]+|[[:space:]]+\z/, "")
      if cleaned.length > 100
        @errors[field] = :too_long
      elsif cleaned.match?(/[\p{Cc}\p{Bidi_Control}]/) || !cleaned.match?(/[\p{L}\p{N}]/)
        @errors[field] = :invalid_format
      else
        return cleaned.freeze
      end
      nil
    end

    def email_address(value)
      value = string(value, :email)
      return unless value

      cleaned = value.strip
      if cleaned.bytesize > TaskPilot::Identity::EmailAddress::MAX_LENGTH
        @errors[:email] = :too_long
      elsif !cleaned.ascii_only? || !TaskPilot::Identity::EmailAddress::FORMAT.match?(cleaned) ||
          value.include?("\0") || cleaned.downcase.end_with?("@#{User::RETIRED_REGISTRATION_DOMAIN}")
        @errors[:email] = :invalid_format
      else
        return cleaned.freeze
      end
      nil
    end

    def password_value(value, field)
      value = string(value, field)
      return unless value

      if value.length > MAX_PASSWORD_LENGTH
        @errors[field] = :too_long
      elsif value.include?("\0")
        @errors[field] = :invalid_format
      else
        return value
      end
      nil
    end
  end
end
