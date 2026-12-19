RSpec.describe "Registration in a browser" do
  before { create(:registration_policy_publication) }

  around do |example|
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  before { allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new) }

  it "supports keyboard navigation and announces validation errors in a narrow Turbo form" do
    browser = page.driver.browser
    browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 840, deviceScaleFactor: 1, mobile: true)
    visit "/register"
    expect(page).to have_css("main h1", text: "Create your account")
    expect(page.find("html")["lang"]).to eq("en")
    expect(page).to have_text("Joining an existing organization requires an invitation.")
    expect(find_field("Name")["autocomplete"]).to eq("name")
    expect(find_field("Organization name")["autocomplete"]).to eq("organization")
    expect(find_field("Email")["autocomplete"]).to eq("email")
    expect(find_field("Password", exact: true)["autocomplete"]).to eq("new-password")
    expect(find_field("Password Confirmation")["autocomplete"]).to eq("new-password")
    expect(page).to have_unchecked_field("I accept the terms")
    expect(page).to have_unchecked_field("I acknowledge the Privacy Policy")
    expect(page.evaluate_script("innerWidth")).to eq(390)
    expect(page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")).to be(true)
    expect(page.evaluate_script("getComputedStyle(document.querySelector('.registration-form')).display")).to eq("grid")

    find_field("Name").send_keys(:tab)
    expect(page.evaluate_script("document.activeElement.id")).to eq("organization_name")
    complete_form("different synthetic passphrase")
    click_button "Create account"
    expect(page).to have_css("#registration-errors[role=alert]")
    expect(page.evaluate_script("document.activeElement.id")).to eq("registration-errors")
    expect(find_field("Password Confirmation")["aria-describedby"]).to eq("password_confirmation-error")
    expect(find_field("Name").value).to eq("Asha Pilot")
    expect(find_field("Password", exact: true).value).to be_empty
    expect(User.count).to eq(0)
  ensure
    browser&.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  it "accepts the CSRF-protected Turbo form and creates only one signup on repeated submission" do
    visit "/register"
    complete_form("synthetic browser passphrase")
    expect(page).to have_css("input[name=authenticity_token]", visible: :hidden)
    page.execute_script(<<~JS)
      window.addEventListener("turbo:submit-start", () => { window.registrationSubmittedWithTurbo = true })
      const form = document.querySelector("form")
      form.requestSubmit()
      form.requestSubmit()
    JS
    expect(page).to have_current_path("/register/check-email")
    expect(page).to have_css("main h1", text: "Verification email sent")
    expect(page.evaluate_script("window.registrationSubmittedWithTurbo")).to be(true)
    expect(User.count).to eq(1)
    expect(RegistrationDelivery.count).to eq(1)
  end

  it "corrects a validation error and completes native signup without JavaScript" do
    browser = page.driver.browser
    browser.execute_cdp("Emulation.setScriptExecutionDisabled", value: true)
    visit "/register"
    complete_form("different synthetic passphrase")
    click_button "Create account"
    expect(page).to have_css("#password_confirmation-error", text: "Enter the same password again.")
    expect(User.count).to eq(0)
    expect(find_field("Email").value).to eq("asha+browser@example.test")
    expect(find_field("Password", exact: true).value).to be_empty
    expect(find_field("Password Confirmation").value).to be_empty
    expect(page).to have_unchecked_field("I accept the terms")
    expect(page).to have_unchecked_field("I acknowledge the Privacy Policy")

    enter_credentials_and_consent("synthetic browser passphrase")
    click_button "Create account"
    expect(page).to have_current_path("/register/check-email")
    expect(User.sole).to be_registration_pending
    expect(RegistrationPolicyAcceptance.pluck(:kind)).to contain_exactly("terms", "privacy")
    expect(RegistrationDelivery.count).to eq(1)
  ensure
    browser&.execute_cdp("Emulation.setScriptExecutionDisabled", value: false)
  end

  it "announces a common password and accepts a long passphrase on retry" do
    visit "/register"
    complete_form("passwordpassword")
    fill_in "Password", with: "passwordpassword", exact: true
    click_button "Create account"
    expect(page).to have_css("#password-error", text: "too common")
    expect(find_field("Password", exact: true)["aria-invalid"]).to eq("true")
    expect(find_field("Password", exact: true).value).to be_empty
    expect(User.count).to eq(0)
    phrase = "a long synthetic passphrase with spaces beyond the previous byte limit".ljust(128, "é")
    enter_credentials_and_consent(phrase, password: phrase)
    click_button "Create account"
    expect(page).to have_current_path("/register/check-email")
    expect(Registration::PasswordDigest.matches?(User.sole.password_digest, phrase)).to be(true)
  end

  def complete_form(confirmation)
    fill_in "Name", with: "Asha Pilot", exact: true
    fill_in "Organization name", with: "Pilot Workspace"
    fill_in "Email", with: "asha+browser@example.test"
    enter_credentials_and_consent(confirmation)
  end

  def enter_credentials_and_consent(confirmation, password: "synthetic browser passphrase")
    fill_in "Password", with: password, exact: true
    fill_in "Password Confirmation", with: confirmation
    check "I accept the terms"
    check "I acknowledge the Privacy Policy"
  end
end
