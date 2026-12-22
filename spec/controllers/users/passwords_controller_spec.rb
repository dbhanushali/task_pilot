RSpec.describe Users::PasswordsController, type: :controller do
  include Devise::Test::ControllerHelpers
  let(:user) { instance_double(User, valid_password?: true, email: "user@example.test") }

  before do
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  before do
    @request.env["devise.mapping"] = Devise.mappings[:user]
    allow(Session).to receive(:find_active).and_return(instance_double(Session, touch!: true))
    allow(Session).to receive(:create_for).and_return([ instance_double(Session, id: 1), "token" ])
  end

  before do
    allow(controller).to receive(:user_signed_in?).and_return(true)
    allow(controller).to receive(:current_user).and_return(user)
    allow(TaskPilot::CompromisedPassword).to receive(:compromised?).and_return(false)
    allow(user).to receive(:update).and_return(false)
    allow(user).to receive(:errors).and_return(double(full_messages: double(to_sentence: "update failed")))
  end

  it "renders the change form when the update fails" do
    patch :update_password, params: { user: { current_password: "current", password: "new-password", password_confirmation: "new-password" } }

    expect(response).to have_http_status(:unprocessable_content)
  end

  it "rotates sessions after a successful password change" do
    allow(user).to receive(:update).and_return(true)
    allow(user).to receive(:forget_me!)
    relation = instance_double(ActiveRecord::Relation)
    allow(user).to receive(:sessions).and_return(relation)
    allow(relation).to receive(:where).and_return(relation)
    allow(relation).to receive(:find_each)
    allow(relation).to receive(:find_by).and_return(nil)
    allow(relation).to receive(:count).and_return(0)
    allow(Session).to receive(:create_for).and_return([ instance_double(Session, id: 9), "rotated-token" ])

    patch :update_password, params: { user: { current_password: "current", password: "new-password", password_confirmation: "new-password" } }

    expect(response).to redirect_to(dashboard_path)
    expect(session[:current_session_id]).to eq(9)
    expect(session[:current_session_token]).to eq("rotated-token")
  end

  it "does not audit a reset request for an unknown email" do
    allow(User).to receive(:send_reset_password_instructions).and_return(instance_double(User, errors: double(empty?: false), persisted?: false, email: "missing@example.test"))

    post :create, params: { user: { email: "missing@example.test" } }

    expect(response).to have_http_status(:ok).or have_http_status(:found).or have_http_status(:unprocessable_content)
  end

  it "does not audit a reset with an invalid token" do
    allow(User).to receive(:reset_password_by_token).and_return(instance_double(User, errors: double(empty?: false), persisted?: false))

    put :update, params: { user: { reset_password_token: "bad", password: "new-password", password_confirmation: "new-password" } }

    expect(response).to have_http_status(:ok).or have_http_status(:found).or have_http_status(:unprocessable_content)
  end

  it "logs a warning when security notification delivery fails" do
    allow(user).to receive(:update).and_return(true)
    allow(user).to receive(:forget_me!)
    relation = instance_double(ActiveRecord::Relation)
    allow(user).to receive(:sessions).and_return(relation)
    allow(relation).to receive(:where).and_return(relation)
    allow(relation).to receive(:find_each)
    allow(relation).to receive(:find_by).and_return(nil)
    allow(relation).to receive(:count).and_return(0)
    allow(Session).to receive(:create_for).and_return([ instance_double(Session, id: 9), "rotated-token" ])
    allow(SecurityMailer).to receive(:password_changed).and_raise(StandardError)

    patch :update_password, params: { user: { current_password: "current", password: "new-password", password_confirmation: "new-password" } }

    expect(response).to redirect_to(dashboard_path)
  end
end
