RSpec.describe SessionsController, type: :controller do
  before do
    @request.env["devise.mapping"] = Devise.mappings[:user]
    allow(Session).to receive(:find_active).and_return(instance_double(Session, touch!: true))
    allow(Session).to receive(:create_for).and_return([ instance_double(Session, id: 1), "token" ])
  end

  it "revokes the current session record on logout" do
    allow(controller).to receive(:user_signed_in?).and_return(true)
    session_record = instance_double(Session, revoke!: true)
    allow(Session).to receive(:find_by).and_return(session_record)
    allow(controller).to receive(:sign_out)
    allow(controller).to receive(:reset_session)

    delete :destroy

    expect(session_record).to have_received(:revoke!)
    expect(response).to redirect_to(login_path)
  end

  it "handles a missing session record on logout" do
    allow(controller).to receive(:user_signed_in?).and_return(true)
    allow(Session).to receive(:find_by).and_return(nil)
    allow(controller).to receive(:sign_out)
    allow(controller).to receive(:reset_session)

    delete :destroy

    expect(response).to redirect_to(login_path)
  end
end
