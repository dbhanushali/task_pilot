module Registration
  module VerificationSubmission
    def self.resend(email)
      Verification.resend(email, invalid: :invalid) { |address| AbuseLimit.resend_recipient(address) }
    end

    def self.confirm(token:, password:)
      Verification.confirm(token: token, password: password) { |email| AbuseLimit.confirm_recipient(email) }
    end
  end
end
