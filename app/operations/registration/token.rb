module Registration
  module Token
    FORMAT = /\A([0-9a-f]{48})\.[0-9a-f]{64}\z/

    def self.nonce(token)
      return unless token.is_a?(String) && token.ascii_only? && token.bytesize == 113

      token[FORMAT, 1]
    end

    def self.for(delivery, purpose)
      key = Rails.application.key_generator.generate_key("task-pilot registration token v1", 32)
      data = [ purpose, delivery.kind, delivery.nonce, delivery.user_id, delivery.email, delivery.expires_at.to_i ].to_json
      "#{delivery.nonce}.#{OpenSSL::HMAC.hexdigest("SHA256", key, data)}"
    end
  end
end
