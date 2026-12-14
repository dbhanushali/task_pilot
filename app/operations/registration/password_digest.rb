require "openssl"

module Registration
  module PasswordDigest
    # Version 1 fixes the work factors, salt size and derived key size.
    FORMAT = /\Ascrypt-v1\$([0-9a-f]{32})\$([0-9a-f]{64})\z/

    def self.create(password)
      salt = SecureRandom.hex(16)
      "scrypt-v1$#{salt}$#{derive(password, salt)}".freeze
    end

    def self.matches?(digest, password)
      return false unless password.is_a?(String) && password.valid_encoding? &&
        (password.encoding == Encoding::UTF_8 || password.ascii_only?) &&
        password.length.between?(1, Input::MAX_PASSWORD_LENGTH) && !password.include?("\0")

      if (match = FORMAT.match(digest))
        ActiveSupport::SecurityUtils.secure_compare(match[2], derive(password, match[1]))
      else
        password.bytesize <= BCrypt::Engine::MAX_SECRET_BYTESIZE && BCrypt::Password.new(digest).is_password?(password)
      end
    rescue BCrypt::Errors::InvalidHash
      false
    end

    def self.derive(password, salt)
      OpenSSL::KDF.scrypt(password, salt: [ salt ].pack("H*"), N: 16_384, r: 8, p: 5, length: 32).unpack1("H*")
    end
    private_class_method :derive
  end
end
