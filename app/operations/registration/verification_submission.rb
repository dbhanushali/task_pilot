module Registration
  module VerificationSubmission
    def self.resend(email)
      return :invalid unless Verification.valid_resend_address?(email)

      Verification.resend(email) { AbuseLimit.resend_recipient(email) }
    end

    def self.confirm(token:, password:)
      Verification.confirm(token: token, password: password) { |email| AbuseLimit.confirm_recipient(email) }
    end
  end
end
