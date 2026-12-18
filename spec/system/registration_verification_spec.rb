RSpec.describe "Registration verification in a browser" do
  before { create(:registration_policy_publication) }

  let(:settings) { Rails.configuration.x.registration }
  let(:password) { "synthetic browser passphrase" }
  let(:email) { "asha+browser@example.test" }

  around do |example|
    previous = [ settings.origin, settings.from ]
    settings.origin = "https://accounts.example.test"
    settings.from = "registration@example.test"
    ActionMailer::Base.deliveries.clear
    example.run
  ensure
    settings.origin, settings.from = previous
    ActionMailer::Base.deliveries.clear
  end

  before do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    @forgery_protection = previous
  end

  after do
    ActionController::Base.allow_forgery_protection = @forgery_protection
  end

  it "verifies in one click from the emailed link without a password and delivers one welcome" do
    register
    expect(page).to have_current_path("/register/check-email")
    expect(page).to have_css("main h1", text: "Verification email sent")
    expect(page).to have_text("A verification confirmation email has been sent to your registered email address.")
    expect(page).to have_no_link("Enter a code from your email")
    expect(page).to have_no_link("Back to registration")
    expect(page).to have_css("form[action='/register/resend']")
    fill_in "Email", with: email
    click_button "Send a new email"
    # The acknowledgement is identical before and after Turbo replaces the form.
    expect(page).to have_field("Email", with: "")
    expect(page).to have_text("A verification confirmation email has been sent to your registered email address.")
    expect(RegistrationDelivery.where(kind: "verification").count).to eq(1)

    RegistrationDeliveryJob.perform_now
    message = ActionMailer::Base.deliveries.last
    link = verification_link(message)
    token = link[/#token=(.+)\z/, 1]

    cookies = page.driver.browser.manage.all_cookies.pluck(:name)
    visit relative(link)
    expect(page).to have_title("Your email is verified · Task Pilot")
    expect(page).to have_css("main h1", text: "Your email is verified")
    expect(page).to have_text("does not sign you in")
    # The fragment is removed from history and never becomes part of the document URL.
    expect(page).to have_current_path("/register/verify", ignore_query: false)
    expect(page.evaluate_script("window.location.hash")).to eq("")
    expect(page.evaluate_script("window.location.href")).not_to include(token)
    expect(page.evaluate_script("JSON.stringify([localStorage, sessionStorage])")).not_to include(token)
    expect(page).not_to have_field("Verification code")
    expect(page).not_to have_field("Your registration password")
    expect(page).not_to have_button("Confirm email")
    expect(page).not_to have_button("Cancel this registration")
    expect(page.driver.browser.manage.all_cookies.pluck(:name)).to eq(cookies)
    expect(User.sole).not_to be_registration_pending

    RegistrationDeliveryJob.perform_now
    expect(ActionMailer::Base.deliveries.count { |mail| mail.subject == "Welcome to Task Pilot" }).to eq(1)
  end

  it "auto-verifies from the fragment even when the deferred application bundle is blocked" do
    message = verification_mail
    link = verification_link(message)
    token = link[/#token=(.+)\z/, 1]
    browser = page.driver.browser
    browser.execute_cdp("Network.enable")
    browser.execute_cdp("Network.setBlockedURLs", urls: [ "*/assets/*.js*" ])
    visit relative(link)

    expect(page).to have_css("main h1", text: "Your email is verified")
    expect(page).to have_current_path("/register/verify", ignore_query: false)
    expect(page.evaluate_script("location.hash.length")).to eq(0)
    expect(page.evaluate_script("window.location.href")).not_to include(token)
    expect(User.sole).not_to be_registration_pending
    expect(RegistrationDelivery.where(kind: "welcome").count).to eq(1)
  ensure
    browser&.execute_cdp("Network.setBlockedURLs", urls: [])
    browser&.execute_cdp("Network.disable")
  end

  it "shows one generic failure for an invalid token link and requests a new email" do
    register
    expect(page).to have_current_path("/register/check-email")
    invalid = "#{'a' * 48}.#{'b' * 64}"
    visit "/register/verify#token=#{invalid}"

    expect(page).to have_css("#verification-errors[role=alert]")
    expect(page).to have_text("Verification could not be completed.")
    expect(page).to have_link("Request a new email")
    expect(page.evaluate_script("document.activeElement.id")).to eq("verification-errors")
    expect(page.evaluate_script("window.location.hash")).to eq("")
    expect(page.body).not_to include(invalid)
    expect(User.sole).to be_registration_pending
    expect(RegistrationDelivery.where(kind: "welcome")).to be_empty
  end

  it "scrubs malformed or ambiguous fragments and shows no credential fields or cancellation" do
    token = mailed_token
    visit "/register/verify#token=#{token}&extra=1"

    expect(page).to have_css("main h1", text: "Verify your email")
    expect(page).to have_current_path("/register/verify", ignore_query: false)
    expect(page.evaluate_script("window.location.hash.length")).to eq(0)
    expect(page).to have_no_field("Verification code")
    expect(page).to have_no_field("Your registration password")
    expect(page).to have_no_button("Confirm email")
    expect(page).to have_no_text("Cancel")
    expect(page).to have_link("Request a new email")
    expect(User.sole).to be_registration_pending
    expect(RegistrationDelivery.sole.revoked_at).to be_nil
  end

  it "renders a usable narrow layout without credential controls" do
    register
    browser = page.driver.browser
    browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 840, deviceScaleFactor: 1, mobile: true)
    visit "/register/verify"
    expect(page).to have_css("main h1", text: "Verify your email")
    expect(page.evaluate_script("innerWidth")).to eq(390)
    expect(page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")).to be(true)
    expect(page).to have_no_field("Verification code")
    expect(page).to have_no_field("Your registration password")
    expect(page).to have_no_button("Confirm email")
    click_link "Request a new email"
    expect(page).to have_current_path("/register/check-email")
    page.go_back
    expect(page).to have_current_path("/register/verify")
    expect(User.sole).to be_registration_pending
  ensure
    browser&.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  def register
    visit "/register"
    fill_in "Name", with: "Asha Pilot", exact: true
    fill_in "Organization name", with: "Pilot Workspace"
    fill_in "Email", with: email
    fill_in "Password", with: password, exact: true
    fill_in "Confirm password", with: password
    check "I accept the terms"
    check "I acknowledge the privacy notice"
    click_button "Create account"
  end

  def mailed_token
    message = verification_mail
    verification_link(message)[/#token=(.+)\z/, 1]
  end

  def verification_link(message)
    html = Nokogiri::HTML(message.html_part.decoded)
    anchor = html.at_css("a")
    expect(anchor).to be_present
    expect(anchor.text).to eq("Click here to verify")
    anchor["href"]
  end

  def verification_mail
    register
    expect(page).to have_current_path("/register/check-email")
    expect(page).to have_css("main h1", text: "Verification email sent")
    RegistrationDeliveryJob.perform_now
    ActionMailer::Base.deliveries.sole
  end

  def relative(link)
    uri = URI.parse(link)
    "#{uri.path}##{uri.fragment}"
  end
end
