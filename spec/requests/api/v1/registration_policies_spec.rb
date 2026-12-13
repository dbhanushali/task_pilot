RSpec.describe "Registration policy publication API", type: :request do
  fixtures :registration_policy_publications

  let(:endpoint) { "/api/v1/registrations/policies" }
  let(:publication) { registration_policy_publications(:current) }
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }

  before { allow(Rails).to receive(:cache).and_return(cache) }

  def result
    JSON.parse(response.body)
  end

  it "returns the approved documents, same-origin URLs and the exact signup revision" do
    get endpoint

    expect(response).to have_http_status(:ok)
    expect(response.headers["ETag"]).to eq(publication.revision)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.headers["Set-Cookie"]).to be_nil
    expect(result).to eq(
      "terms" => { "version" => publication.terms_version, "text" => publication.terms_text, "url" => "#{endpoint}/terms" },
      "privacy" => { "version" => publication.privacy_version, "text" => publication.privacy_text, "url" => "#{endpoint}/privacy" }
    )
    expect(User.count).to eq(0)
  end

  it "returns each document at its published URL" do
    { terms: publication.terms_text, privacy: publication.privacy_text }.each do |kind, text|
      get "#{endpoint}/#{kind}"
      expect(response).to have_http_status(:ok)
      expect(response.headers["ETag"]).to eq(publication.revision)
      expect(result).to eq("kind" => kind.to_s, "version" => publication.public_send("#{kind}_version"), "text" => text)
    end
  end

  it "does not publish previous, withdrawn or missing policy material" do
    publication.update!(current: false)
    get endpoint
    expect(response).to have_http_status(:service_unavailable)
    expect(response.body).not_to include(registration_policy_publications(:previous).terms_text)

    publication.update!(current: true, withdrawn_at: Time.current)
    get "#{endpoint}/terms"
    expect(response).to have_http_status(:service_unavailable)
    expect(result.dig("error", "code")).to eq("policies_unavailable")
    expect(response.body).not_to include(publication.terms_text, publication.terms_version)
    expect(response.headers["ETag"]).to be_nil
  end

  it "protects policy reads with public rate limits and rejects query credentials" do
    get "#{endpoint}/privacy", params: { token: "synthetic-sensitive-query" }
    expect(response).to have_http_status(:bad_request)
    expect(response.body).not_to include("synthetic-sensitive-query")

    allow(cache).to receive(:increment).and_return(nil)
    get endpoint
    expect(response).to have_http_status(:service_unavailable)
    expect(result.dig("error", "code")).to eq("rate_limit_unavailable")
  end

  it "supports HEAD without exposing policy content in the body" do
    head endpoint
    expect(response).to have_http_status(:ok)
    expect(response.headers["ETag"]).to eq(publication.revision)
    expect(response.body).to be_empty
  end
end
