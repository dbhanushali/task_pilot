RSpec.describe "Registration email policy", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let!(:publication) { create(:registration_policy_publication) }
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:fields) do
    { name: "Example", organization_name: "Example Workspace", password: "synthetic signup passphrase",
      password_confirmation: "synthetic signup passphrase", terms_accepted: true, privacy_acknowledged: true }
  end

  before { allow(Rails).to receive(:cache).and_return(cache) }

  maximum = "A.da+Tag@#{'b' * 60}.#{'c' * 60}.#{'d' * 60}.#{'e' * 57}.test"

  shared_examples "consistent email handling" do
    address = "A.da+Tag@example.test"
    [ address, maximum ].each do |email|
      it "stores and resends to the same #{email.bytesize}-byte delivery address after trimming spaces" do
        freeze_time do
          expect { signup("  #{email}  ", true) }.to change(User, :count).by(1)
          expect(User.sole.email).to eq(email)
          original = RegistrationDelivery.sole
          travel 61.seconds
          expect { resend(" #{email.swapcase} ", true) }.to change(RegistrationDelivery, :count).by(1)
          expect(original.reload.revoked_at).to be_present
          expect(RegistrationDelivery.last).to have_attributes(user: User.sole, email: email)
          travel 61.seconds
          expect { resend(email.sub("+Tag", ""), true) }.not_to change(RegistrationDelivery, :count)
        end
      end
    end

    [ " #{maximum}x ", "\t#{address}", "#{address}\r\n", "\v#{address}\f", "a\0@example.test",
      "#{address}\x7f", "a b@example.test", "a..b@example.test", "é@example.test", "\u00a0#{address}",
      "  A@Registration-Retired.Invalid " ].each do |email|
      it "rejects #{email.inspect.truncate(50)} during signup and resend", :aggregate_failures do
        expect(Registration::AbuseLimit).not_to receive(:resend_recipient)
        signup(email, false)
        resend(email, false)
        expect(User.count).to eq(0)
        expect(RegistrationDelivery.count).to eq(0)
      end
    end
  end

  context "through the operations" do
    def signup(email, valid)
      result = Registration::Signup.call(fields.merge(email: email), revision: publication.revision)
      expect(result.status).to eq(valid ? :accepted : :invalid)
      expect(result.errors).to have_key(:email) unless valid
    end

    def resend(email, valid)
      expect(Registration::VerificationSubmission.resend(email)).to eq(valid ? :accepted : :invalid)
    end

    include_examples "consistent email handling"
  end

  context "through JSON" do
    def signup(email, valid)
      post "/api/v1/registrations", params: fields.merge(email: email), as: :json, headers: { "If-Match" => publication.revision }
      expect(response).to have_http_status(valid ? :accepted : :unprocessable_content)
      expect(response.parsed_body.dig("error", "fields")).to have_key("email") unless valid
    end

    def resend(email, valid)
      post "/api/v1/registrations/resend", params: { email: email }, as: :json
      expect(response).to have_http_status(valid ? :accepted : :unprocessable_content)
    end

    include_examples "consistent email handling"
  end

  context "through HTML" do
    def signup(email, valid)
      post "/register", params: fields.merge(email: email, terms_accepted: "1", privacy_acknowledged: "1",
        policy_revision: publication.revision)
      expect(response).to have_http_status(valid ? :see_other : :unprocessable_content)
      expect(response.body).to include('id="email-error"') unless valid
    end

    def resend(email, valid)
      post "/register/resend", params: { email: email }
      expect(response).to have_http_status(valid ? :see_other : :unprocessable_content)
      expect(response.body).to include('id="resend-error"') unless valid
    end

    include_examples "consistent email handling"

    it "keeps the entire trimmed address when another field needs correction" do
      expect(maximum.bytesize).to eq(254)
      post "/register", params: fields.merge(email: "  #{maximum} ", password_confirmation: "wrong",
        terms_accepted: "1", privacy_acknowledged: "1", policy_revision: publication.revision)
      expect(response).to have_http_status(:unprocessable_content)
      field = Nokogiri::HTML(response.body).at_css("#email")
      expect(field["value"]).to eq(maximum)
      expect(field["maxlength"]).to be_nil
    end

    it "does not turn an oversized address into a different valid address on retry" do
      signup(maximum + "x", false)
      expect(Nokogiri::HTML(response.body).at_css("#email")["value"]).to be_blank
    end
  end
end
