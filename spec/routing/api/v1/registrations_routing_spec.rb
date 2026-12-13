RSpec.describe "Registration API v1 routing", type: :routing do
  let(:path) { "/api/v1/registrations" }

  it "dispatches signup to the versioned registration controller" do
    expect(post: path).to route_to("api/v1/registrations#create")
  end

  it "dispatches policy publication and both documents to the versioned policies controller" do
    expect(get: "#{path}/policies").to route_to("api/v1/registration_policies#index")
    %w[terms privacy].each do |kind|
      expect(get: "#{path}/policies/#{kind}").to route_to("api/v1/registration_policies#show", document: kind)
    end
    expect(get: "#{path}/policies/other").not_to be_routable
  end

  it "keeps the read-only landing separate from verification, resend and cancellation" do
    expect(get: "#{path}/verification").to route_to("api/v1/registration_verifications#show")
    expect(post: "#{path}/verification").to route_to("api/v1/registration_verifications#create")
    expect(post: "#{path}/resend").to route_to("api/v1/registration_verifications#resend")
    expect(post: "#{path}/cancellation").to route_to("api/v1/registration_verifications#cancel")
    expect(get: "#{path}/cancellation").not_to be_routable
  end
end
