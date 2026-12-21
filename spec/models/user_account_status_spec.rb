RSpec.describe User do
  describe "account status helpers" do
    it "reports pending, active, status, locked, and deletion predicates" do
      user = User.create!(name: "User", email: "status@example.test", password: "synthetic login passphrase", registration_pending: true)
      expect(user.pending?).to be(true)
      expect(user.status).to eq(user.account_status)

      user.update!(registration_pending: false)
      expect(user.active?).to be(true)
      expect(user.locked?).to be(false)
      expect(user.suspended?).to be(false)
      expect(user.deactivated?).to be(false)
      expect(user.deletion_requested?).to be(false)
      expect(user.deletion_scheduled?).to be(false)

      user.update!(deactivated_at: Time.current)
      expect(user.deactivated?).to be(true)
      expect(user.account_status).to eq("deactivated")

      user.update!(deactivated_at: nil, suspended_at: Time.current)
      expect(user.suspended?).to be(true)
      expect(user.account_status).to eq("suspended")

      user.update!(suspended_at: nil, deletion_requested_at: Time.current, deletion_confirmed_at: nil)
      expect(user.deletion_requested?).to be(true)
      expect(user.account_status).to eq("deletion_requested")

      user.update!(deletion_scheduled_at: Time.current + 1.day, deletion_cancelled_at: nil, deletion_confirmed_at: nil)
      expect(user.deletion_scheduled?).to be(true)
    end

    it "raises when reactivating a suspended deactivated account" do
      user = User.create!(name: "User", email: "reactivate-suspended@example.test", password: "synthetic login passphrase", deactivated_at: Time.current, suspended_at: Time.current)
      expect { user.reactivate! }.to raise_error(ArgumentError, /suspended/)
    end

    it "raises when confirming deletion without a request" do
      user = User.create!(name: "User", email: "confirm-without-request@example.test", password: "synthetic login passphrase")
      expect { user.confirm_deletion!(password: "synthetic login passphrase") }.to raise_error(ArgumentError, /not requested/)
    end

    it "covers locked account status" do
      user = User.create!(name: "User", email: "locked@example.test", password: "synthetic login passphrase", locked_at: Time.current)
      expect(user.locked?).to be(true)
      expect(user.account_status).to eq("locked")
    end
  end
end
