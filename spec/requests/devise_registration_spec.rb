RSpec.describe "Devise registration", type: :request do
  let!(:publication) { create(:registration_policy_publication) }
  let(:password) { "River7!x" }
  let(:fields) do
    { name: "Example", organization_name: "Example workspace", email: "Ada+pilot@example.test",
      password: password, password_confirmation: password, terms_accepted: true, privacy_acknowledged: true }
  end

  before { allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new) }

  it "uses Devise to register and confirm without authenticating a pending user or creating a session" do
    expect(User.devise_modules).to include(:registerable, :database_authenticatable, :confirmable)
    expect(Devise.password_length).to eq(8..128)
    expect(User).to receive(:new_with_session).and_call_original
    post "/api/v1/registrations", params: fields, as: :json, headers: { "If-Match" => publication.revision }
    expect(response).to have_http_status(:accepted)
    user = User.sole
    expect(user).not_to be_confirmed
    expect(user).not_to be_active_for_authentication
    expect(user.valid_password?(password)).to be(true)
    expect(user.valid_password?("incorrect")).to be(false)
    expect(ActionMailer::Base.deliveries).to be_empty
    token = Registration::Token.for(RegistrationDelivery.sole, :verify)
    post "/api/v1/registrations/verification", params: { token: token, password: password }, as: :json
    expect(response).to have_http_status(:ok)
    expect(user.reload).to be_confirmed
    expect(user).to be_active_for_authentication
    expect(request.env.fetch("warden")).not_to be_authenticated(:user)
    expect(response.headers["Set-Cookie"]).to be_nil
  end

  it "keeps the default Devise registration, login and token-only endpoints closed" do
    expect(User).not_to respond_to(:confirm_by_token)
    %w[/users /users/sign_in /users/sign_up /users/confirmation /users/password].each do |path|
      %i[get post].each do |method|
        expect { Rails.application.routes.recognize_path(path, method: method) }.to raise_error(ActionController::RoutingError)
      end
    end
  end

  it "satisfies Devise's model contract without storing a second confirmation credential" do
    Devise::Models.check_fields!(User)
    input = Registration::Input.new(fields)
    expect(input.user.password).to be_nil
    expect(input.user.confirmation_token).to be_nil
    expect(input.user.serializable_hash).not_to have_key("password_digest")
    expect(input.user.inspect).not_to include(input.password_digest)
  end

  it "keeps the proof unconsumed if Devise refuses confirmation" do
    Registration::Signup.call(fields, revision: publication.revision)
    delivery = RegistrationDelivery.sole
    allow_any_instance_of(User).to receive(:confirm).with(ensure_valid: true).and_return(false)
    token = Registration::Token.for(delivery, :verify)
    expect(Registration::Verification.confirm(token: token, password: password)).to eq(:failed)
    expect(delivery.reload.revoked_at).to be_nil
    expect(delivery.user.reload).to be_registration_pending
    expect(RegistrationDelivery.where(kind: "welcome")).to be_empty
  end

  it "issues Devise confirmation instructions through the initial outbox event" do
    expect_any_instance_of(User).to receive(:send_confirmation_instructions).and_call_original
    expect { Registration::Signup.call(fields, revision: publication.revision) }.to change(RegistrationDelivery, :count).by(1)
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it "uses Devise's pending confirmation check for replacement outbox events" do
    Registration::Signup.call(fields, revision: publication.revision)
    original = RegistrationDelivery.sole
    original.update!(created_at: 61.seconds.ago)
    expect_any_instance_of(User).to receive(:resend_confirmation_instructions).and_call_original
    expect { Registration::VerificationSubmission.resend(fields[:email]) }.to change(RegistrationDelivery, :count).by(1)
    expect(original.reload.revoked_at).to be_present
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it "keeps Rails signup and confirmation anonymous with the same eight-character password" do
    expect(User).to receive(:new_with_session).and_call_original
    post "/register", params: fields.merge(terms_accepted: "1", privacy_acknowledged: "1", policy_revision: publication.revision)
    expect(response).to redirect_to("/register/check-email")
    expect(User.sole).not_to be_active_for_authentication
    token = Registration::Token.for(RegistrationDelivery.sole, :verify)
    post "/register/verify", params: { token: token, password: password }
    expect(response).to have_http_status(:ok)
    expect(User.sole).to be_confirmed
    expect(request.env.fetch("warden")).not_to be_authenticated(:user)
  end
end
