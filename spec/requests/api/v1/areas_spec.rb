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

  def create_owner_area(name = "Health")
    owner = User.create!(name: "Owner", email: "#{name.downcase}-owner@example.test", password: password, confirmed_at: Time.current)
    organization = create(:organization)
    create(:membership, :owner, user: owner, organization: organization)
    area = create(:area, organization: organization, name: name)
    [ owner, organization, area ]
  end

  it "requires authentication" do
    post "/api/v1/areas", params: { area: { name: "Health", weight: 2 } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:unauthorized)
  end

  it "creates, updates, archives, restores and deletes an area" do
    owner, organization, area = create_owner_area
    sign_in(owner.email)

    patch "/api/v1/areas/#{area.id}", params: { area: { name: "Updated", weight: 2 } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["area"]["name"]).to eq("Updated")

    post "/api/v1/areas/#{area.id}/archive"
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["area"]["status"]).to eq("archived")

    post "/api/v1/areas/#{area.id}/restore"
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["area"]["status"]).to eq("active")

    delete "/api/v1/areas/#{area.id}"
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["area"]["status"]).to eq("deleted")

    post "/api/v1/areas/#{area.id}/restore_deleted"
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["area"]["status"]).to eq("active")
  end

  it "rejects invalid updates" do
    owner, organization, area = create_owner_area("Invalid")
    sign_in(owner.email)

    patch "/api/v1/areas/#{area.id}", params: { area: { name: "", weight: 0 } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "soft deletes and purges an area" do
    owner, organization, area = create_owner_area("Purge")
    sign_in(owner.email)

    post "/api/v1/areas/#{area.id}/soft_delete"
    expect(response).to have_http_status(:ok)

    post "/api/v1/areas/#{area.id}/purge"
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["status"]).to eq("deleted")
  end

  it "restores an archived area through restore_archived" do
    owner, organization, area = create_owner_area("Archived")
    sign_in(owner.email)
    post "/api/v1/areas/#{area.id}/archive"
    post "/api/v1/areas/#{area.id}/restore_archived"
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["area"]["status"]).to eq("active")
  end

  it "unarchives an area" do
    owner, organization, area = create_owner_area("Unarchive")
    sign_in(owner.email)
    post "/api/v1/areas/#{area.id}/archive"
    post "/api/v1/areas/#{area.id}/unarchive"
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["area"]["status"]).to eq("active")
  end

  it "recovers a deleted area through recover" do
    owner, organization, area = create_owner_area("Recover")
    sign_in(owner.email)
    post "/api/v1/areas/#{area.id}/soft_delete"
    post "/api/v1/areas/#{area.id}/recover"
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["area"]["status"]).to eq("active")
  end

  it "rejects restoring an area outside the recovery period" do
    owner, organization, area = create_owner_area("Expired")
    area.update!(deleted_at: 31.days.ago)
    sign_in(owner.email)
    post "/api/v1/areas/#{area.id}/restore_deleted"
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "rejects purge for an active area" do
    owner, organization, area = create_owner_area("ActivePurge")
    sign_in(owner.email)
    post "/api/v1/areas/#{area.id}/purge"
    expect(response).to have_http_status(:forbidden)
  end

  it "duplicates an area" do
    owner, organization, area = create_owner_area("Duplicate")
    sign_in(owner.email)
    post "/api/v1/areas/#{area.id}/duplicate"
    expect(response).to have_http_status(:created)
    body = JSON.parse(response.body)
    expect(body["area"]["name"]).to eq("Copy of Duplicate")
  end

  it "copies an area" do
    owner, organization, area = create_owner_area("Copy")
    sign_in(owner.email)
    post "/api/v1/areas/#{area.id}/copy"
    expect(response).to have_http_status(:created)
  end

  it "merges areas in the same organization" do
    owner, organization, area = create_owner_area("Target")
    source = create(:area, organization: organization, name: "Source")
    sign_in(owner.email)

    post "/api/v1/areas/merge", params: { target_id: area.id, source_ids: [ source.id ] }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
    source.reload
    expect(source.deleted_at).to be_present
    expect(source.merged_into_id).to eq(area.id)
  end

  it "merges areas through a target member route" do
    owner, organization, area = create_owner_area("RouteTarget")
    source = create(:area, organization: organization, name: "RouteSource")
    sign_in(owner.email)

    post "/api/v1/areas/#{area.id}/merge", params: { source_ids: [ source.id ] }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
  end

  it "rejects merging areas from different organizations" do
    owner, organization, area = create_owner_area("OrgTarget")
    other_org = create(:organization)
    source = create(:area, organization: other_org, name: "OtherSource")
    sign_in(owner.email)

    post "/api/v1/areas/merge", params: { target_id: area.id, source_ids: [ source.id ] }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:forbidden)
  end

  it "filters areas by status" do
    owner, organization, area = create_owner_area("Filter")
    sign_in(owner.email)
    post "/api/v1/areas/#{area.id}/archive"

    get "/api/v1/areas?status=archived"
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["areas"]).not_to be_empty

    get "/api/v1/areas?status=active"
    expect(response).to have_http_status(:ok)
  end

  it "lists deleted areas" do
    owner, organization, area = create_owner_area("Trash")
    sign_in(owner.email)
    post "/api/v1/areas/#{area.id}/soft_delete"

    get "/api/v1/areas?status=deleted"
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["areas"]).not_to be_empty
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
    owner, organization, area = create_owner_area("Show")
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


  it "rejects invalid area creation" do
    owner, organization, area = create_owner_area("InvalidCreate")
    sign_in(owner.email)
    post "/api/v1/areas", params: { area: { organization_id: organization.id, name: "", weight: 0 } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "restores a deleted area through restore" do
    owner, organization, area = create_owner_area("RestoreDeleted")
    sign_in(owner.email)
    post "/api/v1/areas/#{area.id}/soft_delete"
    post "/api/v1/areas/#{area.id}/restore"
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["area"]["status"]).to eq("active")
  end

  it "returns an error when restoring an active area" do
    owner, organization, area = create_owner_area("RestoreActive")
    sign_in(owner.email)
    post "/api/v1/areas/#{area.id}/restore"
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "returns an error when restoring a non-archived area" do
    owner, organization, area = create_owner_area("RestoreArchivedFail")
    sign_in(owner.email)
    post "/api/v1/areas/#{area.id}/restore_archived"
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "lists all areas" do
    owner, organization, area = create_owner_area("AllStatus")
    sign_in(owner.email)
    get "/api/v1/areas?status=all"
    expect(response).to have_http_status(:ok)
  end

  it "rejects merging an area with itself" do
    owner, organization, area = create_owner_area("SelfMerge")
    sign_in(owner.email)
    post "/api/v1/areas/merge", params: { target_id: area.id, source_ids: [ area.id ] }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "returns not found when merging with a missing target" do
    owner, organization, area = create_owner_area("MissingTarget")
    sign_in(owner.email)
    post "/api/v1/areas/merge", params: { target_id: 999999, source_ids: [ area.id ] }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:not_found)
  end

  it "rejects cross-organization merges for admins" do
    admin = User.create!(name: "Admin", email: "merge-admin@example.test", password: password, confirmed_at: Time.current)
    admin.roles << Role.find_by(name: "admin")
    org_one = create(:organization)
    org_two = create(:organization)
    target = create(:area, organization: org_one, name: "Target")
    source = create(:area, organization: org_two, name: "Source")
    sign_in(admin.email)

    post "/api/v1/areas/merge", params: { target_id: target.id, source_ids: [ source.id ] }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:unprocessable_content)
  end


  it "returns an error when restoring an expired deleted area" do
    owner, organization, area = create_owner_area("ExpiredRestore")
    area.update!(deleted_at: 31.days.ago)
    sign_in(owner.email)
    post "/api/v1/areas/#{area.id}/restore"
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "denies non-owners" do
    user = User.create!(name: "Member", email: "member@example.test", password: password, confirmed_at: Time.current)
    organization = create(:organization)
    create(:membership, user: user, organization: organization)
    area = create(:area, organization: organization, name: "Health")
    sign_in(user.email)

    patch "/api/v1/areas/#{area.id}", params: { area: { name: "Nope" } }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:forbidden)
  end
end
