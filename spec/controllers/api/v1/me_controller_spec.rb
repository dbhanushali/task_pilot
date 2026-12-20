RSpec.describe Api::V1::MeController, type: :controller do
  before do
    allow(Session).to receive(:find_active).and_return(nil)
    allow(Session).to receive(:create_for).and_return([ instance_double(Session, id: 1, touch!: true), "token" ])
  end

  let(:user) { create(:user) }

  it "creates a session when none is present" do
    allow(controller).to receive(:user_signed_in?).and_return(true)
    allow(controller).to receive(:current_user).and_return(user)
    get :show
    expect(response).to have_http_status(:ok)
  end
end
