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

  it "confirms from the emailed fragment link with the original password and delivers one welcome" do
    register
    expect(page).to have_current_path("/register/check-email")
    expect(page).to have_css("main h1", text: "Check your email")
    expect(page).to have_css("form[action='/register/resend']")
    fill_in "Email", with: email
    click_button "Send a new email"
    expect(page).to have_text("If eligible, check your email for next steps.")
    expect(RegistrationDelivery.where(kind: "verification").count).to eq(1)

    RegistrationDeliveryJob.perform_now
    message = ActionMailer::Base.deliveries.last
    link = message.body.decoded[%r{https://accounts\.example\.test/register/verify#token=\S+}]
    expect(link).to be_present
    token = link[/#token=(.+)\z/, 1]

    visit relative(link)
    expect(page).to have_css("main h1", text: "Verify your email")
    expect(page).to have_field("Verification code", with: token)
    # The fragment is removed from history and never becomes part of the document URL.
    expect(page.evaluate_script("window.location.hash")).to eq("")
    expect(page.evaluate_script("window.location.href")).not_to include(token)
    expect(page.evaluate_script("JSON.stringify([localStorage, sessionStorage])")).not_to include(token)
    expect(page.evaluate_script("innerWidth")).to be >= 1000
    # No third-party assets are loaded while a credential is present.
    external = page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll("script[src], link[href], img[src]"))
        .map((element) => element.src || element.href)
        .filter((url) => new URL(url, window.location.href).origin !== window.location.origin)
    JS
    expect(external).to eq([])

    cookies = page.driver.browser.manage.all_cookies.pluck(:name)
    fill_in "Your registration password", with: password
    disabled = page.evaluate_script(<<~JS)
      (() => {
        const button = document.querySelector('form[action="/register/verify"] input[type=submit]')
        button.click()
        const disabled = button.disabled
        button.click()
        return disabled
      })()
    JS
    expect(disabled).to be(true)
    expect(page).to have_css("main h1", text: "Your email is verified")
    expect(page).to have_text("does not sign you in")
    expect(page).not_to have_field("Verification code")
    expect(page.driver.browser.manage.all_cookies.pluck(:name)).to eq(cookies)
    expect(User.sole).not_to be_registration_pending

    RegistrationDeliveryJob.perform_now
    expect(ActionMailer::Base.deliveries.count { |mail| mail.subject == "Welcome to Task Pilot" }).to eq(1)
  end

  it "shows one generic failure for a wrong password without activating the account" do
    token = mailed_token
    visit "/register/verify#token=#{token}"
    expect(page).to have_field("Verification code", with: token)

    fill_in "Your registration password", with: "wrong synthetic password"
    click_button "Confirm email"
    expect(page).to have_css("#verification-errors[role=alert]")
    expect(page).to have_text("Verification could not be completed.")
    expect(page.evaluate_script("document.activeElement.id")).to eq("verification-errors")
    expect(page).not_to have_field("Your registration password", with: "wrong synthetic password")
    expect(page.body).not_to include("wrong synthetic password")
    expect(User.sole).to be_registration_pending
    expect(RegistrationDelivery.where(kind: "welcome")).to be_empty
  end

  it "cancels a signup the recipient did not start from the separate cancellation fragment" do
    message = verification_mail
    delivery = RegistrationDelivery.where(kind: "verification").sole
    link = message.body.decoded[%r{https://accounts\.example\.test/register/verify#cancel=\S+}]
    cancellation = URI.parse(link).fragment.delete_prefix("cancel=")

    visit relative(link)
    expect(page).to have_css("details[open]")
    expect(page).to have_field("Cancellation code", with: cancellation)
    expect(page.evaluate_script("window.location.hash")).to eq("")

    cookies = page.driver.browser.manage.all_cookies.pluck(:name)
    click_button "Cancel this registration"
    expect(page).to have_css("main h1", text: "Cancellation request received")
    user = User.sole
    expect(user.email).to end_with("@registration-retired.invalid")
    expect(user.password_digest).to be_nil
    expect(user).to be_registration_pending
    expect(delivery.reload.revoked_at).to be_present
    expect(page.driver.browser.manage.all_cookies.pluck(:name)).to eq(cookies)
  end

  it "offers labelled, keyboard-reachable fields in a narrow layout" do
    token = mailed_token
    browser = page.driver.browser
    browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 840, deviceScaleFactor: 1, mobile: true)
    visit "/register/verify#token=#{token}"
    expect(page.evaluate_script("innerWidth")).to eq(390)
    expect(page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")).to be(true)
    expect(find_field("Verification code")["autocomplete"]).to eq("off")
    expect(find_field("Your registration password")["autocomplete"]).to eq("current-password")

    find_field("Verification code").send_keys(:tab)
    expect(page.evaluate_script("document.activeElement.id")).to eq("registration_password")

    fill_in "Your registration password", with: password
    click_link "Request a new email"
    expect(page).to have_current_path("/register/check-email")
    page.go_back
    expect(page).to have_current_path("/register/verify")
    expect(page).to have_field("Verification code", with: "")
    expect(page).to have_field("Your registration password", with: "")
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
    verification_mail.body.decoded[/#token=(\S+)/, 1]
  end

  def verification_mail
    register
    expect(page).to have_css("main h1", text: "Check your email")
    RegistrationDeliveryJob.perform_now
    ActionMailer::Base.deliveries.sole
  end

  def relative(link)
    uri = URI.parse(link)
    "#{uri.path}##{uri.fragment}"
  end
end
