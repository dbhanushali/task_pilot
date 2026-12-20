RSpec.describe DashboardController, type: :controller do
  include Devise::Test::ControllerHelpers

  before do
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  let(:user) { instance_double(User, name: "Asha") }

  it "creates a session for a remembered login without session keys" do
    allow(controller).to receive(:user_signed_in?).and_return(true)
    allow(controller).to receive(:current_user).and_return(user)
    allow(Session).to receive(:find_active).and_return(nil)
    session_record = instance_double(Session, id: 7, touch!: true)
    allow(Session).to receive(:create_for).and_return([ session_record, "raw-token" ])

    get :index

    expect(session[:current_session_id]).to eq(7)
    expect(session[:current_session_token]).to eq("raw-token")
    expect(response).to have_http_status(:ok)
  end

  it "touches an active session" do
    allow(controller).to receive(:user_signed_in?).and_return(true)
    allow(controller).to receive(:current_user).and_return(user)
    session_record = instance_double(Session, touch!: true)
    allow(Session).to receive(:find_active).and_return(session_record)

    get :index

    expect(session_record).to have_received(:touch!)
    expect(response).to have_http_status(:ok)
  end

  it "signs out and redirects when an existing session is expired" do
    allow(controller).to receive(:user_signed_in?).and_return(true)
    allow(controller).to receive(:current_user).and_return(user)
    allow(Session).to receive(:find_active).and_return(nil)
    controller.session[:current_session_id] = 1
    controller.session[:current_session_token] = "token"
    allow(controller).to receive(:sign_out)
    allow(controller).to receive(:reset_session)

    get :index

    expect(response).to redirect_to(login_path)
  end

  it "authorizes an allowed record" do
    allow(controller).to receive(:user_signed_in?).and_return(true)
    real_user = create(:user)
    allow(controller).to receive(:current_user).and_return(real_user)
    allow(Session).to receive(:find_active).and_return(instance_double(Session, touch!: true))

    expect(controller.send(:authorize, real_user, :show?)).to eq(real_user)
  end

  it "raises for a forbidden record" do
    allow(controller).to receive(:user_signed_in?).and_return(true)
    real_user = create(:user)
    other = create(:user)
    allow(controller).to receive(:current_user).and_return(other)
    allow(Session).to receive(:find_active).and_return(instance_double(Session, touch!: true))

    expect { controller.send(:authorize, real_user, :show?) }.to raise_error(ApplicationController::NotAuthorizedError)
  end

  it "resolves a policy scope" do
    allow(controller).to receive(:user_signed_in?).and_return(true)
    real_user = create(:user)
    allow(controller).to receive(:current_user).and_return(real_user)
    allow(Session).to receive(:find_active).and_return(instance_double(Session, touch!: true))

    expect(controller.send(:policy_scope, User)).to include(real_user)
  end

  it "renders an expired session response for API paths" do
    allow(controller).to receive(:user_signed_in?).and_return(true)
    allow(controller).to receive(:current_user).and_return(user)
    allow(Session).to receive(:find_active).and_return(nil)
    controller.session[:current_session_id] = 1
    controller.session[:current_session_token] = "token"
    allow(controller).to receive(:sign_out)
    allow(controller).to receive(:reset_session)
    allow(controller).to receive(:api_request?).and_return(true)

    get :index

    expect(response).to have_http_status(:unauthorized)
  end
end
