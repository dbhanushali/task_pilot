RSpec.describe "Rails account pages", type: :request do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }
  let(:email) { "asha+login@example.test" }
  let(:name) { "Asha <script>alert(1)</script>" }
  let!(:identity) do
    User.create!(name: name, email: email, password: password, confirmed_at: Time.current)
  end

  before { allow(Rails).to receive(:cache).and_return(cache) }

  def sign_in_via_api(headers: {})
    post "/api/v1/sessions", params: { email: email, password: password }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }.merge(headers)
    expect(response).to have_http_status(:ok)
  end

  def csrf_token_from(path)
    get path
    Nokogiri::HTML(response.body).at_css('meta[name="csrf-token"]')["content"]
  end

  it "renders an accessible login form that targets the JSON API" do
    get "/login"

    expect(response).to have_http_status(:ok)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.headers["Referrer-Policy"]).to eq("no-referrer")
    expect(response.headers["X-Robots-Tag"]).to eq("noindex, nofollow")
    html = Nokogiri::HTML(response.body)
    expect(html.at_css("h1").text).to eq("Sign in")
    form = html.at_css("form")
    expect(form["action"]).to eq("/api/v1/sessions")
    expect(form["data-controller"]).to eq("login")
    expect(html.at_css('label[for="email"]').text).to eq("Email")
    expect(html.at_css('label[for="password"]').text).to eq("Password")
    expect(html.at_css('input[name="email"]')["autocomplete"]).to eq("username")
    expect(html.at_css('input[name="email"]')["required"]).to eq("required")
    expect(html.at_css('input[name="password"]')["autocomplete"]).to eq("current-password")
    expect(html.at_css('input[name="password"]')["required"]).to eq("required")
    expect(response.body).not_to include(password)
  end

  it "sends an already authenticated visitor from login to the dashboard" do
    sign_in_via_api

    get "/login"
    expect(response).to redirect_to("/dashboard")
    expect(response).to have_http_status(:see_other)
  end

  it "redirects anonymous dashboard requests to login without exposing data" do
    get "/dashboard"

    expect(response).to redirect_to("/login?redirect_to=%2Fdashboard")
    expect(response).to have_http_status(:see_other)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.headers["Referrer-Policy"]).to eq("no-referrer")
    expect(response.body).not_to include(name, email)
  end

  it "shows only the escaped welcome message and logout link on the dashboard" do
    sign_in_via_api

    get "/dashboard"

    expect(response).to have_http_status(:ok)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.headers["X-Robots-Tag"]).to eq("noindex, nofollow")
    html = Nokogiri::HTML(response.body)
    expect(html.at_css("main h1").text).to eq("Welcome, #{name}")
    expect(response.body).not_to include("<script>alert(1)</script>")
    links = html.css("main a")
    expect(links.map(&:text)).to eq([ "Log out" ])
    expect(links.sole["href"]).to eq("/logout")
    expect(links.sole["data-turbo-method"]).to eq("delete")
  end

  it "clears the session on logout and requires authentication again" do
    sign_in_via_api

    delete "/logout"
    expect(response).to redirect_to("/login")
    expect(response).to have_http_status(:see_other)
    expect(response.headers["Cache-Control"]).to eq("no-store")

    get "/dashboard"
    expect(response).to redirect_to("/login?redirect_to=%2Fdashboard")
  end

  it "rejects logout without a valid CSRF token and keeps the session active" do
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    token = csrf_token_from("/login")
    sign_in_via_api(headers: { "X-CSRF-Token" => token })

    delete "/logout"
    expect(response).to have_http_status(:unprocessable_content)
    get "/dashboard"
    expect(response).to have_http_status(:ok)

    dashboard_token = csrf_token_from("/dashboard")
    delete "/logout", headers: { "X-CSRF-Token" => dashboard_token }
    expect(response).to redirect_to("/login")
    get "/dashboard"
    expect(response).to redirect_to("/login?redirect_to=%2Fdashboard")
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  it "does not allow logout through GET" do
    expect { Rails.application.routes.recognize_path("/logout", method: :get) }
      .to raise_error(ActionController::RoutingError)
  end
end
