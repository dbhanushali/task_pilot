require "timeout"

RSpec.describe "Concurrent registration verification" do
  self.use_transactional_tests = false
  fixtures :registration_policy_publications

  let(:address) { "concurrent-verification@example.test" }
  let(:password) { "synthetic confirmation phrase" }

  def race(&operation)
    ready = Queue.new
    start = Queue.new
    threads = Array.new(2) do
      Thread.new do
        User.connection_pool.with_connection do |connection|
          ready << connection.select_value("SELECT pg_backend_pid()")
          start.pop
          operation.call
        end
      end
    end
    pids = Timeout.timeout(10) { Array.new(2) { ready.pop } }
    2.times { start << true }
    expect(pids.uniq.size).to eq(2)
    Timeout.timeout(10) { threads.map(&:value) }
  ensure
    2.times { start << true } if start
    threads&.each { |thread| thread.join(5) }
  end

  def pending_user
    user = User.create!(name: "Concurrent Recipient", email: address,
      password_digest: BCrypt::Password.create(password), registration_pending: true)
    publication = registration_policy_publications(:current)
    %w[terms privacy].each do |kind|
      RegistrationPolicyAcceptance.create!(user: user, registration_policy_publication: publication,
        kind: kind, document_version: publication.public_send("#{kind}_version"), accepted_at: Time.current)
    end
    user
  end

  after do
    if defined?(RegistrationDelivery)
      users = User.where(email: address)
      RegistrationDelivery.where(user_id: users).delete_all
      RegistrationPolicyAcceptance.where(user_id: users).delete_all
      users.delete_all
    end
  end

  it "creates a single replacement generation under competing resends" do
    delivery = RegistrationDelivery.issue!(user: pending_user, kind: "verification")
    delivery.update_columns(created_at: 61.seconds.ago)

    expect(race { Registration::Verification.resend(address) }).to eq([ :accepted, :accepted ])
    expect(RegistrationDelivery.where(user: delivery.user, kind: "verification").count).to eq(2)
    expect(RegistrationDelivery.where(user: delivery.user, revoked_at: nil).count).to eq(1)
  end

  it "verifies once and creates one welcome across separate connections" do
    delivery = RegistrationDelivery.issue!(user: pending_user, kind: "verification")
    token = Registration::Token.for(delivery, :verify)

    expect(race { Registration::Verification.confirm(token: token, password: password) }).to contain_exactly(:verified, :failed)
    expect(RegistrationDelivery.where(user: delivery.user, kind: "welcome").count).to eq(1)
    expect(delivery.user.reload).not_to be_registration_pending
  end
end
