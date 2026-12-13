module TaskPilot
  module Identity
    # One canonical email policy for every signup, lookup, and recovery path:
    # trim surrounding whitespace, compare case-insensitively, and preserve
    # dots and plus tags instead of folding provider-specific aliases.
    module EmailAddress
      MAX_LENGTH = 254

      # Supported ASCII format. Rejects multiple addresses, missing delimiters,
      # and control characters instead of silently trimming them.
      FORMAT = %r{\A[a-z0-9!#$%&'*+/=?^_`{|}~-]+(?:\.[a-z0-9!#$%&'*+/=?^_`{|}~-]+)*@[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)+\z}i

      def self.canonical(value)
        value.to_s.strip.downcase
      end
    end
  end
end
