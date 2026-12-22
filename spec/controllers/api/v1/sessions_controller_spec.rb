RSpec.describe Api::V1::SessionsController, type: :controller do
  describe "#notify_login_security" do
    it "covers the rescue branch" do
      user = instance_double(User)
      session_record = instance_double(Session, id: 1, user_agent: "ua", ip_address: "1.2.3.4")

      relation = double("relation")
      allow(user).to receive(:sessions).and_return(relation)
      allow(relation).to receive(:where).and_return(relation)
      allow(relation).to receive(:not).and_return(relation)
      allow(relation).to receive(:exists?).and_return(false)
      allow(SecurityMailer).to receive(:new_device_login).and_raise(StandardError)

      controller.send(:notify_login_security, user, session_record)
    end
  end
end
