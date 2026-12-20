require "swagger_helper"

RSpec.describe "Password reset contract", type: :request do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }
  let(:email) { "asha+reset@example.test" }

  before do
    allow(Rails).to receive(:cache).and_return(cache)
    @user = User.create!(name: "Asha Pilot", email: email, password: password, confirmed_at: Time.current)
  end

  path "/api/v1/passwords" do
    post "Request password reset instructions" do
      tags "Password reset"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/PasswordResetRequest" }

      response "202", "Generic acknowledgement" do
        let(:payload) { { email: email } }
        schema "$ref" => "#/components/schemas/Accepted"
        run_test!
      end

      response "422", "Invalid email" do
        let(:payload) { { email: "not-an-email" } }
        schema "$ref" => "#/components/schemas/Error"
        run_test!
      end

      response "400", "Malformed JSON or query parameters" do
        let(:payload) { [] }
        schema "$ref" => "#/components/schemas/Error"
        run_test!
      end

      response "413", "Request exceeds 16 KiB" do
        let(:payload) { { value: "x" * 16_384 } }
        schema "$ref" => "#/components/schemas/Error"
        run_test!
      end

      response "415", "Expected uncompressed application/json" do
        let(:"Content-Type") { "text/plain" }
        let(:payload) { "{}" }
        schema "$ref" => "#/components/schemas/Error"
        run_test!
      end
    end

    put "Reset a password with a token" do
      tags "Password reset"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/PasswordReset" }
      let(:token) { @user.send(:set_reset_password_token) }
      let(:payload) { { reset_password_token: token, password: "new synthetic passphrase", password_confirmation: "new synthetic passphrase" } }

      response "200", "Password reset and signed in" do
        schema "$ref" => "#/components/schemas/PasswordResetResult"
        run_test! { expect(response.headers["Set-Cookie"]).to include("_task_pilot_session=") }
      end

      response "422", "Invalid token or password" do
        let(:payload) { { reset_password_token: "0" * 10, password: "new synthetic passphrase", password_confirmation: "new synthetic passphrase" } }
        schema "$ref" => "#/components/schemas/Error"
        run_test!
      end
    end
  end
end
