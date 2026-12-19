require "swagger_helper"

RSpec.describe "Authentication contract", type: :request do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }
  let(:email) { "asha+login@example.test" }
  let(:payload) { { email: email, password: password } }

  before do
    allow(Rails).to receive(:cache).and_return(cache)
    User.create!(name: "Asha Pilot", email: email, password: password, confirmed_at: Time.current)
  end

  path "/api/v1/sessions" do
    post "Sign in with email and password" do
      tags "Authentication"
      description "Authenticates a confirmed active account with Devise and rotates the browser session. " \
        "Failures use a uniform response for unknown, inactive and wrong-password identities."
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/Credentials" }

      response "200", "Authenticated with a rotated session cookie" do
        schema "$ref" => "#/components/schemas/Session"
        run_test! { expect(response.headers["Set-Cookie"]).to include("_task_pilot_session=") }
      end

      response "401", "Invalid credentials" do
        let(:payload) { { email: email, password: "incorrect synthetic phrase" } }
        schema "$ref" => "#/components/schemas/Error"
        run_test! { expect(response.headers["Set-Cookie"]).to be_nil }
      end

      response "422", "Invalid input or CSRF token" do
        let(:payload) { {} }
        schema "$ref" => "#/components/schemas/Error"
        run_test!
      end

      response "400", "Malformed JSON, query parameters or non-object body" do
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

      response "429", "Source or account limit reached" do
        before { allow(Authentication::RateLimit).to receive(:check).and_return(60) }
        header "Retry-After", schema: { type: :integer }, description: "Seconds until the limit resets."
        schema "$ref" => "#/components/schemas/Error"
        run_test! { expect(response.headers["Retry-After"]).to eq("60") }
      end

      response "503", "Throttling service unavailable" do
        before { allow(Authentication::RateLimit).to receive(:check).and_return(:unavailable) }
        schema "$ref" => "#/components/schemas/Error"
        run_test!
      end

      response "500", "Unexpected internal error" do
        before { allow(Authentication::SignIn).to receive(:call).and_raise("synthetic failure") }
        schema "$ref" => "#/components/schemas/Error"
        run_test! { expect(response.body).not_to include("synthetic failure") }
      end
    end
  end
end
