module Registration
  class Input
    REQUIRED_FIELDS = %w[name organization_name email password password_confirmation terms_accepted privacy_acknowledged].freeze
    FIELDS = (REQUIRED_FIELDS + %w[website form_started_at]).freeze
    MIN_PASSWORD_LENGTH = Devise.password_length.min
    MAX_PASSWORD_LENGTH = Devise.password_length.max

    attr_reader :name, :organization_name, :email, :errors, :user

    def initialize(attributes)
      @errors = {}
      if attributes.is_a?(Hash)
        password = validate_attributes(attributes)
      else
        @errors[:input] = :invalid_type
      end
      if @errors.empty?
        @user = User.new_with_session({ name: name, email: email, password: password, registration_pending: true }, {})
        @user.clean_up_passwords
      end
      @errors.freeze
    end

    def password_digest
      raise ArgumentError, "Registration input is invalid" unless errors.empty?

      user.encrypted_password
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

      if names.include?("website")
        @errors[:website] = :bot_detected unless values[:website].blank?
      end

      if names.include?("form_started_at")
        timestamp = case values[:form_started_at]
        when Integer then values[:form_started_at]
        when String then Integer(values[:form_started_at], 10) rescue nil
        else nil
        end
        if timestamp.nil?
          @errors[:form_started_at] = :invalid_format
        elsif Time.current.to_i - timestamp < 2
          @errors[:form_started_at] = :too_fast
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

      result = TaskPilot::Identity::EmailAddress.parse(value)
      @errors[:email] = result.error if result.error
      result.address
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
