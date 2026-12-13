module Registration
  module VerificationSubmission
    def self.resend(email)
      return :invalid unless Verification.valid_resend_address?(email)

      limit = AbuseLimit.resend_recipient(email)
      return :unavailable if limit == :unavailable
      return :accepted if limit

      Verification.resend(email)
    end

    def self.confirm(token:, password:)
      Verification.confirm(token: token, password: password) { |email| AbuseLimit.confirm_recipient(email) }
    end
  end
end
