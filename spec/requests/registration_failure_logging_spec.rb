RSpec.describe "Registration failure logging", type: :request do
  let!(:publication) { create(:registration_policy_publication) }
  let(:email) { "log-probe@example.test" }
  let(:password) { "synthetic log probe password" }
  let(:signup) do
    { name: "Log Probe", organization_name: "Example", email: email, password: password,
      password_confirmation: password, terms_accepted: true, privacy_acknowledged: true }
  end
  let(:delivery) { RegistrationDelivery.sole }
  let(:verification) { Registration::Token.for(delivery, :verify) }
  let(:cancellation) { Registration::Token.for(delivery, :cancel) }

  before { allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new) }

  def capture_logs
    output = StringIO.new
    sink = ActiveSupport::Logger.new(output)
    Rails.logger.broadcast_to(sink)
    yield
    output.string
  ensure
    Rails.logger.stop_broadcasting_to(sink)
  end

  def submit(adapter, action, fields)
    if adapter == :api
      suffix = { signup: "", resend: "/resend", confirm: "/verification", cancel: "/cancellation" }
      post "/api/v1/registrations#{suffix.fetch(action)}", params: fields.to_json,
        headers: { "CONTENT_TYPE" => "application/json", "HTTP_IF_MATCH" => publication.revision }
    else
      suffix = { signup: "", resend: "/resend", confirm: "/verify", cancel: "/cancel" }
      post "/register#{suffix.fetch(action)}", params: fields
    end
  end

  def state
    [ User, Organization, Membership, RegistrationPolicyAcceptance, RegistrationDelivery ].map do |model|
      model.order(:id).map(&:attributes)
    end
  end

  %i[api html].each do |adapter|
    %i[signup resend confirm cancel].each do |action|
      it "rolls back #{adapter} #{action} without leaking credentials at any log level" do
        if action == :signup
          fields = adapter == :api ? signup : signup.merge(terms_accepted: "1", privacy_acknowledged: "1",
            policy_revision: publication.revision)
          secrets = [ email, password, "synthetic verification marker", "synthetic cancellation marker" ]
        else
          Registration::Signup.call(signup, revision: publication.revision)
          delivery.update!(created_at: 2.minutes.ago)
          fields = { resend: { email: email }, confirm: { token: verification, password: password },
                     cancel: { token: cancellation } }.fetch(action)
          secrets = [ email, password, verification, cancellation ]
        end

        failure = RuntimeError.new(secrets.join(" "))
        if action == :cancel
          allow(RegistrationDelivery).to receive(:find_by).and_return(delivery)
          allow_any_instance_of(User).to receive(:update!).and_raise(failure)
        else
          allow(RegistrationDelivery).to receive(:issue!).and_raise(failure)
        end

        original = state
        log = capture_logs { submit(adapter, action, fields) }
        expect(response).to have_http_status(:internal_server_error)
        expect(state).to eq(original)
        expect(response.body).to include(adapter == :api ? "internal_error" : "could not be completed")
        expect(log).to include("Processing by", "RuntimeError", "Completed 500")
        aggregate_failures "sensitive data" do
          outputs = { log: log, body: response.body, headers: response.headers.to_h.values.join }
          outputs.each do |channel, text|
            secrets.each_with_index do |secret, index|
              expect(text.include?(secret)).to be(false), "Sensitive field #{index} reached the #{channel}"
            end
          end
        end
      end
    end
  end
end
