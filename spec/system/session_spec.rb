RSpec.describe "Account login in a browser" do
  let(:password) { "synthetic browser login passphrase" }
  let(:email) { "asha+browser-login@example.test" }

  before do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    User.create!(name: "Asha Pilot", email: email, password: password, confirmed_at: Time.current)
  end

  around do |example|
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  it "calls the login API, redirects to the dashboard and logs out" do
    visit "/login"
    expect(page).to have_css("main h1", text: "Sign in")

    fill_in "Email", with: email
    fill_in "Password", with: "wrong synthetic phrase"
    click_button "Sign in"
    expect(page).to have_css("#login-error", text: "Invalid username or password")
    expect(page).to have_current_path("/login")

    fill_in "Email", with: email
    fill_in "Password", with: password
    click_button "Sign in"
    expect(page).to have_current_path("/dashboard")
    expect(page).to have_css("main h1", text: "Welcome, Asha Pilot")
    expect(page).to have_link("Log out", href: "/logout")

    click_link "Log out"
    expect(page).to have_current_path("/login")
    visit "/dashboard"
    expect(page).to have_current_path("/login?redirect_to=%2Fdashboard")
  end
end
