RSpec.describe "Areas JSON API", type: :request do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }

  before do
    allow(Rails).to receive(:cache).and_return(cache)
    Role.ensure_defaults!
  end

  def sign_in(email)
    post "/api/v1/sessions", params: { email: email, password: password }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
  end

  it "requires authentication" do
    post "/api/v1/areas", params: { area: { name: "Health", weight: 2 } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:unauthorized)
  end

  it "creates an area for an organization owner" do
    owner = User.create!(name: "Owner", email: "owner@example.test", password: password, confirmed_at: Time.current)
    organization = create(:organization)
    create(:membership, :owner, user: owner, organization: organization)
    sign_in(owner.email)

    post "/api/v1/areas", params: { area: { organization_id: organization.id, name: "Health", description: "Physical health", weight: 3 } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:created)
    body = JSON.parse(response.body)
    expect(body["area"]["name"]).to eq("Health")
    expect(body["area"]["weight"]).to eq(3.0)
    expect(Area.last.organization).to eq(organization)
  end

  it "creates an area with flat params" do
    owner = User.create!(name: "Owner2", email: "owner2@example.test", password: password, confirmed_at: Time.current)
    organization = create(:organization)
    create(:membership, :owner, user: owner, organization: organization)
    sign_in(owner.email)

    post "/api/v1/areas", params: { organization_id: organization.id, name: "Career", weight: 2 }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:created)
  end

  it "rejects invalid area creation" do
    owner = User.create!(name: "Owner3", email: "owner3@example.test", password: password, confirmed_at: Time.current)
    organization = create(:organization)
    create(:membership, :owner, user: owner, organization: organization)
    sign_in(owner.email)

    post "/api/v1/areas", params: { area: { organization_id: organization.id, name: "", weight: 0 } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "denies creation to non-owners" do
    user = User.create!(name: "Member", email: "member@example.test", password: password, confirmed_at: Time.current)
    organization = create(:organization)
    create(:membership, user: user, organization: organization)
    sign_in(user.email)

    post "/api/v1/areas", params: { area: { organization_id: organization.id, name: "Health", weight: 1 } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:forbidden)
  end

  it "allows admins to create areas" do
    admin = User.create!(name: "Admin", email: "adminarea@example.test", password: password, confirmed_at: Time.current)
    admin.roles << Role.find_by(name: "admin")
    organization = create(:organization)
    sign_in(admin.email)

    post "/api/v1/areas", params: { area: { organization_id: organization.id, name: "Health", weight: 1 } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:created)
  end

  it "lists areas for organization members" do
    user = User.create!(name: "Member2", email: "member2@example.test", password: password, confirmed_at: Time.current)
    organization = create(:organization)
    create(:membership, user: user, organization: organization)
    create(:area, organization: organization, name: "Health")
    sign_in(user.email)

    get "/api/v1/areas"
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["areas"]).to be_an(Array)
  end

  it "shows an area to an organization owner" do
    owner = User.create!(name: "Owner4", email: "owner4@example.test", password: password, confirmed_at: Time.current)
    organization = create(:organization)
    create(:membership, :owner, user: owner, organization: organization)
    area = create(:area, organization: organization, name: "Health")
    sign_in(owner.email)

    get "/api/v1/areas/#{area.id}"
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["area"]["id"]).to eq(area.id)
  end

  it "returns not found for a missing area" do
    user = User.create!(name: "User4", email: "user4@example.test", password: password, confirmed_at: Time.current)
    sign_in(user.email)

    get "/api/v1/areas/999999"
    expect(response).to have_http_status(:not_found)
  end
end
