module Authentication
  class Input
    REQUIRED_FIELDS = %w[email password].freeze
    OPTIONAL_FIELDS = %w[remember_me website form_started_at].freeze
    FIELDS = (REQUIRED_FIELDS + OPTIONAL_FIELDS).freeze

    attr_reader :email, :password, :remember_me, :website, :form_started_at, :errors

    def initialize(attributes)
      @errors = {}
      unless attributes.is_a?(Hash)
        @errors[:input] = :invalid_keys
        return
      end

      keys = attributes.keys.map(&:to_s)
      unless (REQUIRED_FIELDS - keys).empty? && (keys - FIELDS).empty? && keys.size == keys.uniq.size
        @errors[:input] = :invalid_keys
        return
      end

      values = attributes.transform_keys(&:to_s)
      @email = email_address(values["email"])
      @password = password_value(values["password"])
      @remember_me = remember_me_value(values["remember_me"]) if keys.include?("remember_me")
      @website = values["website"] if keys.include?("website")
      @form_started_at = values["form_started_at"] if keys.include?("form_started_at")
      validate_bot_protection(keys)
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

    def remember_me_value(value)
      case value
      when true, "true", "1", 1 then true
      when false, "false", "0", 0, nil then false
      else
        @errors[:remember_me] = :invalid_format
        nil
      end
    end

    def validate_bot_protection(keys)
      if keys.include?("website") && @website.present?
        @errors[:website] = :bot_detected
      end

      if keys.include?("form_started_at")
        timestamp = case @form_started_at
        when Integer then @form_started_at
        when String then Integer(@form_started_at, 10) rescue nil
        else nil
        end
        if timestamp.nil?
          @errors[:form_started_at] = :invalid_format
        elsif Time.current.to_i - timestamp < 2
          @errors[:form_started_at] = :too_fast
        end
      end
    end
  end
end
