module TaskPilot
  module Identity
    # Preserve delivery case, dots and plus tags. Fold case only for identity.
    module EmailAddress
      MAX_LENGTH = 254
      RETIRED_DOMAIN = "registration-retired.invalid"
      Result = Data.define(:address, :error)

      # Supported ASCII format. Rejects multiple addresses, missing delimiters,
      # and control characters instead of silently trimming them.
      FORMAT = %r{\A[a-z0-9!#$%&'*+/=?^_`{|}~-]+(?:\.[a-z0-9!#$%&'*+/=?^_`{|}~-]+)*@[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)+\z}i

      def self.parse(value)
        # String#strip also removes control bytes. Reject them before trimming.
        unless value.is_a?(String) && value.ascii_only? && !value.match?(/[[:cntrl:]]/)
          return Result.new(nil, :invalid_format)
        end

        address = value.strip
        return Result.new(nil, :too_long) if address.bytesize > MAX_LENGTH
        return Result.new(nil, :invalid_format) unless FORMAT.match?(address)
        return Result.new(nil, :invalid_format) if canonical(address).end_with?("@#{RETIRED_DOMAIN}")

        Result.new(address.freeze, nil)
      end

      # Keep lookup compatible with legacy database rows containing whitespace.
      def self.canonical(value)
        value.to_s.strip.downcase
      end
    end
  end
end
