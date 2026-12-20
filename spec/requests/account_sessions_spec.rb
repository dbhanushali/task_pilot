RSpec.describe "Account sessions", type: :request do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }
  let(:email) { "asha+sessions@example.test" }
  let!(:identity) do
    User.create!(name: "Asha Pilot", email: email, password: password, confirmed_at: Time.current)
  end

  before { allow(Rails).to receive(:cache).and_return(cache) }

  def sign_in
    post "/api/v1/sessions", params: { email: email, password: password }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)
  end

  it "redirects unauthenticated users" do
    get "/account/sessions"
    expect(response).to redirect_to(login_path)
  end

  it "lists active sessions" do
    sign_in
    extra, _raw = Session.create_for(identity, instance_double(ActionDispatch::Request, user_agent: "TestAgent", remote_ip: "198.51.100.20"))

    get "/account/sessions"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Active sessions")
  end

  it "revokes another session" do
    sign_in
    extra, _raw = Session.create_for(identity, instance_double(ActionDispatch::Request, user_agent: "TestAgent", remote_ip: "198.51.100.20"))

    delete "/account/sessions/#{extra.id}"
    expect(response).to redirect_to(account_sessions_path)
    expect(extra.reload.revoked_at).to be_present
  end

  it "revokes the current session" do
    sign_in
    current = Session.where(user: identity).where.not(id: nil).order(:id).last
    # ensure a current session id exists by using the last created record

    delete "/account/sessions/#{current.id}"
    expect(response).to redirect_to(login_path)
  end

  it "revokes all sessions" do
    sign_in
    Session.create_for(identity, instance_double(ActionDispatch::Request, user_agent: "TestAgent", remote_ip: "198.51.100.20"))

    delete "/account/sessions"
    expect(response).to redirect_to(login_path)
    expect(Session.where(user: identity, revoked_at: nil).count).to eq(0)
  end

  it "handles a missing session" do
    sign_in
    delete "/account/sessions/999999"
    expect(response).to redirect_to(account_sessions_path)
  end
end
