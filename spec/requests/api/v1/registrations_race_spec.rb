require "timeout"

RSpec.describe "Concurrent registration requests", type: :request do
  self.use_transactional_tests = false
  fixtures :registration_policy_publications

  let(:addresses) { [ "API.Race+Signup@example.test", "api.race+signup@EXAMPLE.TEST" ] }
  let(:organization_name) { "Stage 07 API race workspace" }

  it "returns the same accepted body on two connections with one set of durable writes" do
    post "/api/v1/registrations", params: "unprocessed", headers: { "CONTENT_TYPE" => "text/plain" }
    expect(response).to have_http_status(:unsupported_media_type)

    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    revision = registration_policy_publications(:current).revision
    ready = Queue.new
    resume = Queue.new

    allow(User).to receive(:_insert_record).and_wrap_original do |operation, *arguments, **keywords|
      ready << User.connection_pool.with_connection { |connection| connection.select_value("SELECT pg_backend_pid()") }
      resume.pop
      operation.call(*arguments, **keywords)
    end

    threads = addresses.map do |email|
      Thread.new do
        User.connection_pool.with_connection do
          client = ActionDispatch::Integration::Session.new(Rails.application)
          attributes = { name: "Race Tester", organization_name: organization_name, email: email,
            password: "synthetic race password", password_confirmation: "synthetic race password",
            terms_accepted: true, privacy_acknowledged: true }
          client.post("/api/v1/registrations", params: attributes.to_json,
            headers: { "CONTENT_TYPE" => "application/json", "HTTP_IF_MATCH" => revision })
          [ client.response.status, client.response.body ]
        end
      end
    end

    pids = Timeout.timeout(10) { Array.new(2) { ready.pop } }
    2.times { resume << true }
    outcomes = Timeout.timeout(10) { threads.map(&:value) }

    expect(pids.uniq.size).to eq(2)
    expect(outcomes.map(&:first)).to eq([ 202, 202 ])
    expect(outcomes.map(&:last).uniq.size).to eq(1)
    user = User.where(email: addresses).sole
    expect(user.organizations.sole).to eq(Organization.where(name: organization_name).sole)
    expect(user.memberships.sole.role).to eq("owner")
    expect(RegistrationPolicyAcceptance.where(user: user).count).to eq(2)
    expect(RegistrationDelivery.where(user: user).count).to eq(1)
  ensure
    2.times { resume << true } if resume
    threads&.each { |thread| thread.join(5) }
    users = User.where(email: addresses)
    RegistrationDelivery.where(user_id: users).delete_all
    RegistrationPolicyAcceptance.where(user_id: users).delete_all
    Membership.where(user_id: users).delete_all
    users.delete_all
    Organization.where(name: organization_name).delete_all
  end
end
