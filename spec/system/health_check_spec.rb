require "rails_helper"

RSpec.describe "Application health in a browser" do
  it "renders the healthy status" do
    visit rails_health_check_path

    expect(page).to have_css("body[style*='green']", visible: :all)
  end
end
