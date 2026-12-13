require "timeout"

RSpec.describe "Concurrent verification JSON API requests", type: :request do
  self.use_transactional_tests = false
  fixtures :registration_policy_publications

  let(:address) { "concurrent-api-verification@example.test" }
  let(:password) { "synthetic concurrent HTTP phrase" }

  before do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    @user = User.create!(name: "Concurrent HTTP tester", email: address, registration_pending: true,
      password_digest: BCrypt::Password.create(password))
    publication = registration_policy_publications(:current)
    %w[terms privacy].each do |kind|
      RegistrationPolicyAcceptance.create!(user: @user, registration_policy_publication: publication,
        kind: kind, document_version: publication.public_send("#{kind}_version"), accepted_at: Time.current)
    end
    @delivery = RegistrationDelivery.issue!(user: @user, kind: "verification")
  end

  after do
    RegistrationDelivery.where(user: @user).delete_all if @user
    RegistrationPolicyAcceptance.where(user: @user).delete_all if @user
    @user&.destroy!
  end

  def parallel(action, attributes)
    ready = Queue.new
    start = Queue.new
    threads = Array.new(2) do
      Thread.new do
        User.connection_pool.with_connection do |connection|
          ready << connection.select_value("SELECT pg_backend_pid()")
          start.pop
          client = ActionDispatch::Integration::Session.new(Rails.application)
          client.post("/api/v1/registrations/#{action}", params: attributes.to_json,
            headers: { "CONTENT_TYPE" => "application/json" })
          [ client.response.status, client.response.body ]
        end
      end
    end
    expect(Timeout.timeout(10) { Array.new(2) { ready.pop } }.uniq.size).to eq(2)
    2.times { start << true }
    Timeout.timeout(10) { threads.map(&:value) }
  ensure
    2.times { start << true } if start
    threads&.each { |thread| thread.join(5) }
  end

  it "replaces a generation once across concurrent resends" do
    @delivery.update_columns(created_at: 61.seconds.ago)
    outcomes = parallel("resend", { email: address })
    expect(outcomes.map(&:first)).to eq([ 202, 202 ])
    expect(outcomes.map(&:last).uniq.size).to eq(1)
    expect(RegistrationDelivery.where(user: @user, kind: "verification").count).to eq(2)
    expect(RegistrationDelivery.where(user: @user, revoked_at: nil).count).to eq(1)
  end

  it "confirms once and writes one welcome across concurrent confirmations" do
    outcomes = parallel("verification", { token: Registration::Token.for(@delivery, :verify), password: password })
    expect(outcomes.map(&:first)).to contain_exactly(200, 422)
    expect(RegistrationDelivery.where(user: @user, kind: "welcome").count).to eq(1)
    expect(@user.reload).not_to be_registration_pending
  end
end
