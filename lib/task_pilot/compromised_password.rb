module TaskPilot
  module CompromisedPassword
    COMMON_PASSWORDS = %w[
      password 123456 123456789 12345678 qwerty abc123 password1 111111 1234567 123123
      admin letmein welcome monkey dragon football baseball iloveyou trustno1 1234 000000
    ].freeze

    def self.compromised?(password)
      return false unless password.is_a?(String)

      COMMON_PASSWORDS.include?(password.downcase.strip)
    end
  end
end
