RSpec.describe Users::PasswordsController, type: :controller do
  let(:user) { instance_double(User, valid_password?: true) }

  before do
    @request.env["devise.mapping"] = Devise.mappings[:user]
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

    expect(response).to have_http_status(:unprocessable_entity)
  end
end
