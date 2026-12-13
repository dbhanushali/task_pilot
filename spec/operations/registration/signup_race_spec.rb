require "timeout"

RSpec.describe "Concurrent registration signup" do
  self.use_transactional_tests = false
  fixtures :registration_policy_publications

  let(:addresses) { [ "Atomic.Race+signup@example.test", "atomic.race+signup@EXAMPLE.TEST" ] }
  let(:organization_name) { "Registration concurrency probe" }

  it "lets one PostgreSQL insert win after both submissions passed validation" do
    operation_class = Registration::Signup
    publication = registration_policy_publications(:current)
    ready = Queue.new
    resume = Queue.new
    password = "concurrent synthetic phrase"

    allow(User).to receive(:_insert_record).and_wrap_original do |operation, *arguments, **keywords|
      ready << User.connection_pool.with_connection { |connection| connection.select_value("SELECT pg_backend_pid()") }
      resume.pop
      operation.call(*arguments, **keywords)
    end

    threads = addresses.map do |email|
      Thread.new do
        User.connection_pool.with_connection do
          operation_class.call(
            { name: "Race Tester", organization_name: organization_name, email: email, password: password,
              password_confirmation: password, terms_accepted: true, privacy_acknowledged: true },
            revision: publication.revision
          ).to_h
        end
      end
    end

    pids = Timeout.timeout(10) { Array.new(2) { ready.pop } }
    2.times { resume << true }
    outcomes = Timeout.timeout(10) { threads.map(&:value) }

    expect(pids.uniq.size).to eq(2)
    expect(outcomes).to eq(Array.new(2, { status: :accepted, errors: {} }))
    user = User.where(email: addresses).sole
    expect(user).to be_registration_pending
    expect(user.memberships.sole.role).to eq("owner")
    expect(Organization.where(name: organization_name).sole).to eq(user.organizations.sole)
    expect(RegistrationPolicyAcceptance.where(user: user).pluck(:kind)).to contain_exactly("terms", "privacy")
  ensure
    2.times { resume << true } if resume
    threads&.each { |thread| thread.join(5) }
    if publication
      users = User.where(email: addresses)
      RegistrationDelivery.where(user_id: users).delete_all
      RegistrationPolicyAcceptance.where(user_id: users, registration_policy_publication: publication).delete_all
      Membership.where(user_id: users).delete_all
      users.delete_all
      Organization.where(name: organization_name).delete_all
    end
  end
end
