require "swagger_helper"

RSpec.describe "Registration contract", type: :request do
  let!(:publication) { create(:registration_policy_publication) }

  before { allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new) }

  let(:revision) { publication.revision }
  let(:password) { "synthetic test passphrase" }
  let(:signup) do
    { name: "Alex", organization_name: "Test workspace", email: "alex@example.test",
      password: password, password_confirmation: password, terms_accepted: true, privacy_acknowledged: true }
  end
  let(:delivery) do
    Registration::Signup.call(signup, revision: revision)
    RegistrationDelivery.sole
  end

  shared_examples "limited requests" do |requires_delivery: false|
    response "429", "Source or global limit reached. Wait before retrying." do
      header "Retry-After", schema: { type: :integer }, description: "Seconds until the limit resets."
      schema "$ref" => "#/components/schemas/Error"
      before { allow(Registration::AbuseLimit).to receive(:check).and_return(60) }
      run_test! { expect(response.headers["Retry-After"]).to eq("60") }
    end

    reason = "Required service or policy publication unavailable"
    reason += ". Code delivery_unavailable means no signup or replacement code was created." if requires_delivery
    response "503", reason do
      schema "$ref" => "#/components/schemas/Error"
      context "when throttling is unavailable" do
        before { allow(Registration::AbuseLimit).to receive(:check).and_return(:unavailable) }
        run_test!
      end
      if requires_delivery
        context "when delivery is unavailable" do
          before { allow(RegistrationMailer).to receive(:perform_deliveries).and_return(false) }
          run_test! { expect(response.parsed_body.dig("error", "code")).to eq("delivery_unavailable") }
        end
      end
    end

    response "500", "Unexpected internal error" do
      schema "$ref" => "#/components/schemas/Error"
      before { allow(Registration::AbuseLimit).to receive(:check).and_raise("synthetic failure") }
      run_test! { expect(response.body).not_to include("synthetic failure") }
    end
  end

  shared_examples "JSON submission" do |requires_delivery: false, email_input: nil|
    include_examples "limited requests", requires_delivery: requires_delivery

    response "400", "Malformed JSON, non-object body or query parameters" do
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

    response "422", "Invalid fields or failed verification" do
      let(:payload) { { unexpected: true } }
      schema "$ref" => "#/components/schemas/Error"
      run_test!
      if email_input
        context "with a control character around the email" do
          let(:payload) { (email_input == :signup ? signup : {}).merge(email: "\tperson@example.test") }
          run_test! { expect(response.parsed_body.dig("error", "code")).to eq("invalid_input") }
        end
      end
      if email_input == :signup
        context "below the eight-character minimum" do
          let(:password) { "River7!" }
          let(:payload) { signup }
          run_test! { expect(response.parsed_body.dig("error", "fields")).to eq("password" => "too_short") }
        end
        context "with a predictable password" do
          let(:password) { "x" * 15 }
          let(:payload) { signup }
          run_test! { expect(response.parsed_body.dig("error", "fields")).to eq("password" => "too_common") }
        end
      end
    end
  end

  shared_examples "no query parameters" do
    response "400", "Query parameters are not supported" do
      schema "$ref" => "#/components/schemas/Error"
      it "rejects query parameters" do |example|
        get example.metadata[:path_item][:template].sub("{document}", "terms"), params: { extra: "value" }
        assert_response_matches_metadata(example.metadata)
      end
    end
  end

  path "/api/v1/registrations/policies" do
    get "Read the current terms and privacy notice" do
      tags "Policies"
      produces "application/json"
      description "Copy the quoted ETag into the If-Match header when registering."

      response "200", "Current policy pair" do
        header "ETag", schema: { type: :string }, description: "Strong revision of both documents."
        schema "$ref" => "#/components/schemas/Policies"
        run_test! { expect(response.headers["ETag"]).to eq(revision) }
      end
      include_examples "no query parameters"
      include_examples "limited requests"
    end
  end

  path "/api/v1/registrations/policies/{document}" do
    get "Read a single policy" do
      tags "Policies"
      produces "application/json"
      parameter name: :document, in: :path, schema: { type: :string, enum: %w[terms privacy] }
      let(:document) { "terms" }

      response "200", "Current document" do
        header "ETag", schema: { type: :string }, description: "Strong revision of both documents."
        schema "$ref" => "#/components/schemas/Policy"
        run_test!
      end
      include_examples "no query parameters"
      include_examples "limited requests"
    end
  end

  path "/api/v1/registrations" do
    post "Register a new organization" do
      tags "Registration"
      description "Creates a pending owner and a new workspace. Existing addresses receive the same acknowledgement."
      consumes "application/json"
      produces "application/json"
      parameter name: "If-Match", in: :header, required: true, schema: { type: :string },
        description: "Quoted ETag from GET /api/v1/registrations/policies."
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/Signup" }
      let(:"If-Match") { revision }
      let(:payload) { signup }

      response "202", "Check your email if eligible" do
        schema "$ref" => "#/components/schemas/Accepted"
        run_test! { expect(User.sole).to be_registration_pending }
      end
      response "412", "Policies changed. Review both documents again." do
        let(:"If-Match") { '"old"' }
        schema "$ref" => "#/components/schemas/Error"
        run_test!
      end
      response "428", "The policy revision is required" do
        let(:"If-Match") { "" }
        schema "$ref" => "#/components/schemas/Error"
        run_test!
      end
      include_examples "JSON submission", requires_delivery: true, email_input: :signup
    end
  end

  path "/api/v1/registrations/verification" do
    get "Read verification instructions" do
      tags "Verification"
      produces "application/json"
      response "200", "Instructions only. No code is consumed." do
        schema "$ref" => "#/components/schemas/Instructions"
        run_test!
      end
      include_examples "no query parameters"
    end

    post "Confirm an email address" do
      tags "Verification"
      description "Requires the latest verification code and original password. Codes expire after 24 hours by default. " \
        "Five failed password attempts block confirmation for 15 minutes, including across resends."
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/Confirmation" }
      let(:payload) { {} }

      response "200", "Verified without creating a session" do
        let(:payload) { { token: Registration::Token.for(delivery, :verify), password: password } }
        schema "$ref" => "#/components/schemas/Verified"
        run_test! { expect(response.headers["Set-Cookie"]).to be_nil }
      end
      include_examples "JSON submission"
    end
  end

  path "/api/v1/registrations/resend" do
    post "Request another verification email" do
      tags "Verification"
      description "An eligible resend invalidates the old codes. Allow 60 seconds between emails. " \
        "Up to five requests per address per fixed hourly window."
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/Resend" }
      let(:payload) { { email: signup[:email] } }

      response "202", "Generic acknowledgement, including unknown and recipient-limited addresses" do
        schema "$ref" => "#/components/schemas/Accepted"
        run_test!
      end
      include_examples "JSON submission", requires_delivery: true, email_input: :resend
    end
  end

  path "/api/v1/registrations/cancellation" do
    post "Cancel a registration you did not start" do
      tags "Verification"
      description "Use the separate cancellation code without a password. Valid cancellation revokes the pending " \
        "credential and releases the address for a fresh signup. Established accounts are unchanged."
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/Cancellation" }
      let(:payload) { {} }

      response "202", "Generic acknowledgement even for an invalid or expired code" do
        let(:payload) { { token: Registration::Token.for(delivery, :cancel) } }
        schema "$ref" => "#/components/schemas/Accepted"
        run_test! { expect(delivery.user.reload.password_digest).to be_nil }
      end
      include_examples "JSON submission"
    end
  end
end
