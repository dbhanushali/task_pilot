RSpec.describe "Session logout audit branch", type: :request do
  it "logs out when no user is signed in" do
    delete "/logout"

    expect(response).to have_http_status(:found).or have_http_status(:see_other).or have_http_status(:ok)
  end
end
