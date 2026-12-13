module Registration
  module PolicyApi
    def self.index(env)
      with_publication(env) { |publication| documents(publication) }
    end

    def self.document(env)
      kind = ActionDispatch::Request.new(env).path_parameters.fetch(:document)
      with_publication(env) { |publication| documents(publication).fetch(kind).except(:url).merge(kind: kind) }
    end

    def self.with_publication(env)
      ApiEndpoint.with_public_limits(env) do
        publication = RegistrationPolicyPublication.current!
        ApiEndpoint.json(200, yield(publication), { "etag" => publication.revision })
      rescue RegistrationPolicyPublication::Unavailable
        ApiEndpoint.error(503, "policies_unavailable", "Registration is temporarily unavailable.")
      end
    end
    private_class_method :with_publication

    def self.documents(publication)
      base = TaskPilot::RegistrationTransport::POLICIES_PATH
      {
        "terms" => { version: publication.terms_version, text: publication.terms_text, url: "#{base}/terms" },
        "privacy" => { version: publication.privacy_version, text: publication.privacy_text, url: "#{base}/privacy" }
      }
    end
    private_class_method :documents
  end
end
