class Api::V1::RegistrationPoliciesController < Api::V1::RegistrationBaseController
  before_action :load_publication
  rescue_from RegistrationPolicyPublication::Unavailable, with: :policies_unavailable

  def index
    render json: documents
  end

  def show
    kind = request.path_parameters.fetch(:document)
    render json: documents.fetch(kind).except(:url).merge(kind: kind)
  end

  private

  def load_publication
    @publication = RegistrationPolicyPublication.current!
    response.set_header("ETag", @publication.revision)
  end

  def documents
    {
      "terms" => { version: @publication.terms_version, text: @publication.terms_text, url: api_v1_registration_policy_path("terms") },
      "privacy" => { version: @publication.privacy_version, text: @publication.privacy_text, url: api_v1_registration_policy_path("privacy") }
    }
  end
end
