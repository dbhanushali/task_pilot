require "timeout"

RSpec.describe "Registration retirement" do
  include ActiveSupport::Testing::TimeHelpers

  let(:password) { "synthetic retirement phrase" }
  let(:email) { "retirement+signup@example.test" }
  let(:attributes) do
    { name: "Retirement Tester", organization_name: "Retirement Lab", email: email,
      password: password, password_confirmation: password, terms_accepted: true, privacy_acknowledged: true }
  end
  let!(:publication) { create(:registration_policy_publication) }

  def signup
    Registration::Signup.call(attributes, revision: publication.revision)
    User.find_by!(email: email)
  end

  def lifetime(seconds)
    allow(Rails.configuration.x.registration).to receive(:pending_lifetime_seconds).and_return(seconds)
  end

  it "keeps the claim, address and organization before the deadline" do
    user = signup
    organization = user.organizations.sole
    delivery = RegistrationDelivery.sole
    deadline = user.registration_pending_deadline

    travel_to(deadline - 1.second, with_usec: true) do
      expect(Registration::Retirement.retire(user)).to eq(:skipped)
      expect(RegistrationRetirementJob.perform_now).to be_empty
    end

    expect(user.reload).to have_attributes(email: email, registration_retired_at: nil)
    expect(user.password_digest).to be_present
    expect(user.organizations).to contain_exactly(organization)
    expect(delivery.reload.revoked_at).to be_nil
  end

  it "retires at the deadline and retains audit evidence without the identity data" do
    user = signup
    organization = user.organizations.sole
    delivery = RegistrationDelivery.sole
    deadline = user.registration_pending_deadline

    travel_to(deadline, with_usec: true) do
      expect(Registration::Retirement.retire(user)).to eq(:retired)
    end

    expect(user.reload.email).to end_with("@registration-retired.invalid")
    expect(user.name).to eq("Retired registration")
    expect(user.password_digest).to be_nil
    expect(user.registration_retired_at).to eq(deadline)
    expect(user).to be_registration_pending
    expect(user.registration_verification_failures).to eq(0)
    expect(user.registration_verification_window_at).to be_nil
    expect(delivery.reload.email).to eq(user.email)
    expect(delivery.revoked_at).to eq(deadline)
    expect(RegistrationDelivery.where(email: email)).to be_empty
    expect(RegistrationPolicyAcceptance.where(user: user).count).to eq(2)
    expect(Organization.exists?(organization.id)).to be(false)
    expect(Membership.where(user: user)).to be_empty
    expect(User.exists?(user.id)).to be(true)
  end

  it "refuses to dispatch proof for a claim past its deadline" do
    lifetime(1.hour)
    user = signup
    delivery = RegistrationDelivery.sole
    token = Registration::Token.for(delivery, :verify)

    travel_to(user.registration_pending_deadline + 1.second, with_usec: true) do
      RegistrationDeliveryJob.perform_now
    end

    expect(ActionMailer::Base.deliveries).to be_empty
    expect(delivery.reload.revoked_at).to be_present
    expect(delivery.delivered_at).to be_nil
    expect(Registration::Verification.confirm(token: token, password: password)).to eq(:failed)
  end

  it "retires one stale claim once and never revisits a retired row" do
    user = signup
    deadline = user.registration_pending_deadline

    travel_to(deadline + 1.hour, with_usec: true) do
      expect(Registration::Retirement.retire_expired).to eq({ retired: 1 })
    end

    retired_attributes = user.reload.attributes
    expect(Registration::Retirement.retire(user)).to eq(:skipped)
    expect(RegistrationRetirementJob.perform_now).to be_empty
    expect(user.reload.attributes).to eq(retired_attributes)
  end

  it "leaves verified accounts, their organization and their evidence untouched" do
    user = signup
    delivery = RegistrationDelivery.sole
    Registration::Verification.confirm(token: Registration::Token.for(delivery, :verify), password: password)
    verified_at = user.reload.email_verified_at
    deadline = user.registration_pending_deadline

    travel_to(deadline + 1.hour, with_usec: true) do
      expect(RegistrationRetirementJob.perform_now).to be_empty
    end

    expect(user.reload).to have_attributes(email: email, email_verified_at: verified_at,
      registration_retired_at: nil, registration_pending: false)
    expect(user.password_digest).to be_present
    expect(user.organizations.sole).to be_present
    expect(RegistrationPolicyAcceptance.where(user: user).count).to eq(2)
  end

  it "keeps a shared organization that another membership still owns" do
    user = signup
    organization = user.organizations.sole
    other = create(:user, :verified)
    Membership.create!(user: other, organization: organization, role: "member")
    deadline = user.registration_pending_deadline

    travel_to(deadline + 1.hour, with_usec: true) do
      expect(RegistrationRetirementJob.perform_now).to eq({ retired: 1 })
    end

    expect(Organization.exists?(organization.id)).to be(true)
    expect(organization.memberships.sole.user).to eq(other)
    expect(Membership.where(user: user)).to be_empty
    expect(user.reload.registration_retired_at).to be_present
  end

  it "rejects the original proof after retirement and never activates the account" do
    user = signup
    delivery = RegistrationDelivery.sole
    token = Registration::Token.for(delivery, :verify)
    cancellation = Registration::Token.for(delivery, :cancel)
    deadline = user.registration_pending_deadline

    travel_to(deadline, with_usec: true) { Registration::Retirement.retire(user) }

    expect(Registration::Verification.confirm(token: token, password: password)).to eq(:failed)
    expect(Registration::Verification.cancel(token: cancellation)).to eq(:accepted)
    expect(user.reload).to be_registration_retired
    expect(user.email_verified_at).to be_nil
    expect(RegistrationDelivery.where(kind: "welcome")).to be_empty
  end

  it "stops resending past the deadline and releases the address for a fresh signup" do
    lifetime(1.hour)
    user = signup
    original_organization = user.organizations.sole
    token = Registration::Token.for(RegistrationDelivery.sole, :verify)
    deadline = user.registration_pending_deadline

    travel_to(deadline + 1.second, with_usec: true) do
      expect(Registration::Verification.confirm(token: token, password: password)).to eq(:failed)
      expect { expect(Registration::Verification.resend(email)).to eq(:accepted) }
        .not_to change { RegistrationDelivery.count }
    end

    expect(user.reload.registration_retired_at).to be_present

    replacement_password = "fresh replacement phrase"
    result = Registration::Signup.call(attributes.merge(password: replacement_password,
      password_confirmation: replacement_password), revision: publication.revision)
    expect(result.status).to eq(:accepted)
    replacement = User.find_by!(email: email)
    expect(replacement).not_to eq(user)
    expect(replacement).to be_registration_pending
    expect(replacement.password_digest).to be_present
    expect(replacement.organizations.sole.id).not_to eq(original_organization.id)
    expect(User.find(user.id)).to be_registration_retired
  end
end

RSpec.describe "Concurrent registration retirement", :committed_db do
  include_context "committed registration policy"

  let(:address) { "concurrent-retirement@example.test" }
  let(:password) { "synthetic retirement phrase" }

  def race(&operation)
    ready = Queue.new
    start = Queue.new
    threads = Array.new(2) do |index|
      Thread.new do
        User.connection_pool.with_connection do |connection|
          ready << connection.select_value("SELECT pg_backend_pid()")
          start.pop
          operation.call(index)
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

  def expired_pending_user
    user = User.create!(name: "Concurrent Recipient", email: address,
      password_digest: BCrypt::Password.create(password), registration_pending: true)
    organization = Organization.create!(name: "Concurrent Lab")
    Membership.create!(user: user, organization: organization, role: "owner")
    user.update_columns(created_at: 8.days.ago)
    user
  end

  it "retires one expired claim exactly once across separate workers" do
    user = expired_pending_user
    organization = user.organizations.sole

    expect(race { Registration::Retirement.retire(user) }).to contain_exactly(:retired, :skipped)
    expect(RegistrationRetirementJob.perform_now).to be_empty
    expect(user.reload.registration_retired_at).to be_present
    expect(Membership.where(user: user)).to be_empty
    expect(Organization.exists?(organization.id)).to be(false)
  end

  it "cannot activate an expired claim while a worker retires it" do
    user = expired_pending_user
    delivery = RegistrationDelivery.issue!(user: user, kind: "verification")
    token = Registration::Token.for(delivery, :verify)

    outcomes = race do |index|
      next Registration::Verification.confirm(token: token, password: password) if index.zero?

      Registration::Retirement.retire(user)
    end

    expect(outcomes).to all(satisfy { |outcome| %i[failed retired].include?(outcome) })
    expect(user.reload).to be_registration_retired
    expect(user.email_verified_at).to be_nil
    expect(RegistrationDelivery.where(kind: "welcome")).to be_empty
  end
end
