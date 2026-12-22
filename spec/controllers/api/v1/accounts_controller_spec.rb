RSpec.describe Api::V1::AccountsController, type: :controller do
  describe "security branches" do
    it "covers reauthentication failure in deactivate" do
      allow(controller).to receive(:require_admin!)
      allow(controller).to receive(:recently_authenticated?).and_return(false)
      allow(controller).to receive(:render_error)
      controller.send(:deactivate)
    end

    it "covers mailer failure in deactivate" do
      user = instance_double(User, deactivate!: true, reload: instance_double(User))
      allow(controller).to receive(:require_admin!)
      allow(controller).to receive(:recently_authenticated?).and_return(true)
      allow(controller).to receive(:current_user).and_return(user)
      allow(controller).to receive(:render_error)
      allow(controller).to receive(:render)
      allow(controller).to receive(:account_json).and_return({})
      allow(SecurityMailer).to receive(:account_deactivated).and_raise(StandardError)
      controller.send(:deactivate)
    end

    it "covers reauthentication failure in cancel_deletion" do
      allow(controller).to receive(:require_super_admin!)
      allow(controller).to receive(:recently_authenticated?).and_return(false)
      allow(controller).to receive(:render_error)
      controller.send(:cancel_deletion)
    end
  end
end
