require "rails_helper"

RSpec.describe "Application health" do
  it "reports that the application booted" do
    get rails_health_check_path

    expect(response).to have_http_status(:ok)
  end
end
