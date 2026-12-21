RSpec.describe "Swagger UI", type: :system do
  it "loads the local contract and expands the signup request without submitting it" do
    visit "/api-docs"
    expect(page).to have_title("Task Pilot API")
    expect(page).to have_css(".opblock", count: 32)
    expect(page).to have_css(".opblock-summary", text: "Sign in with email and password")
    find(".opblock-summary", text: "Register a new organization").click
    expect(page).to have_text("If-Match")
    expect(page).to have_text("password_confirmation")
    expect(page).to have_button("Try it out")
    instructions = find(".opblock-summary", text: "Read verification instructions")
    instructions.click
    within instructions.ancestor(".opblock") do
      click_button "Try it out"
      click_button "Execute"
      expect(page).to have_css(".live-responses-table", text: "verification link")
    end
    expect(page.evaluate_script("performance.getEntriesByType('resource').every(r => new URL(r.name).origin === location.origin)")).to be(true)
    expect(User.count).to eq(0)
  end
end
