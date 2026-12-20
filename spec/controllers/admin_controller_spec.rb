RSpec.describe AdminController, type: :controller do
  before do
    @request.env["devise.mapping"] = Devise.mappings[:user]
    allow(Session).to receive(:find_active).and_return(instance_double(Session, touch!: true))
    allow(Session).to receive(:create_for).and_return([ instance_double(Session, id: 1), "token" ])
  end

  let(:user) { create(:user) }

  it "redirects non-admin browser users" do
    allow(controller).to receive(:user_signed_in?).and_return(true)
    allow(controller).to receive(:current_user).and_return(user)
    get :index
    expect(response).to redirect_to(dashboard_path)
  end

  it "redirects anonymous users to login" do
    allow(controller).to receive(:user_signed_in?).and_return(false)
    allow(controller).to receive(:current_user).and_return(nil)
    get :index
    expect(response).to redirect_to(login_path)
  end

  it "allows admin users" do
    Role.ensure_defaults!
    admin = create(:user)
    admin.roles << Role.find_by(name: "admin")
    allow(controller).to receive(:user_signed_in?).and_return(true)
    allow(controller).to receive(:current_user).and_return(admin)
    get :index
    expect(response).to have_http_status(:ok)
  end

  it "renders a forbidden JSON response when treated as an API request" do
    allow(controller).to receive(:user_signed_in?).and_return(true)
    allow(controller).to receive(:current_user).and_return(user)
    allow(controller).to receive(:api_request?).and_return(true)
    get :index
    expect(response).to have_http_status(:forbidden)
  end
end
