module Registration
  module PolicyEvidence
    class StalePublication < StandardError; end

    def self.record!(user:, input:, revision:)
      raise ArgumentError, "Registration input is invalid" unless input.errors.empty?

      RegistrationPolicyAcceptance.transaction(requires_new: true) do
        registrant = User.lock("FOR SHARE").find_by(id: user.id) if user.persisted?
        canonical = TaskPilot::Identity::EmailAddress
        unless registrant && canonical.canonical(registrant.email) == canonical.canonical(input.email)
          raise ArgumentError, "Registration user does not match the input"
        end

        publication = current_publication!(revision)
        evidence = { user: registrant, registration_policy_publication: publication, accepted_at: Time.current }
        RegistrationPolicyAcceptance.create!([
          evidence.merge(kind: "terms", document_version: publication.terms_version),
          evidence.merge(kind: "privacy", document_version: publication.privacy_version)
        ])
      end
    end

    def self.current_publication!(revision)
      publication = RegistrationPolicyPublication.current!
      return publication if publication.revision == revision

      raise StalePublication, "Registration policies changed. Review the current publications."
    end

    def self.valid_for_activation?(user:, time:)
      evidence = RegistrationPolicyAcceptance.where(user: user)
        .pluck(:registration_policy_publication_id, :kind, :document_version)
        .group_by(&:first)
        .transform_values { |rows| rows.to_h { |_, kind, version| [ kind, version ] } }

      RegistrationPolicyPublication.approved(time).where(id: evidence.keys).lock("FOR SHARE")
        .select(:id, :terms_version, :privacy_version).any? do |publication|
          evidence.fetch(publication.id) == { "terms" => publication.terms_version, "privacy" => publication.privacy_version }
        end
    end
  end
end
