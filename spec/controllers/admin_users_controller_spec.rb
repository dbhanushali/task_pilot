RSpec.describe Admin::UsersController, type: :controller do
  describe "authorization helper branches" do
    before do
      allow(controller).to receive(:redirect_to)
    end

    it "covers signed-out safe navigation in require_super_admin!" do
      allow(controller).to receive(:current_user).and_return(nil)
      controller.send(:require_super_admin!)
    end

    it "covers the early return in deactivate" do
      user = User.new(id: 1)
      allow(User).to receive_message_chain(:friendly, :find).and_return(user)
      controller.params[:id] = "1"
      allow(controller).to receive(:authorize_user!).and_return(false)
      controller.send(:deactivate)
    end

    it "covers the early return in reactivate" do
      user = User.new(id: 1)
      allow(User).to receive_message_chain(:friendly, :find).and_return(user)
      controller.params[:id] = "1"
      allow(controller).to receive(:authorize_user!).and_return(false)
      controller.send(:reactivate)
    end

    it "covers mailer failure in deactivate" do
      user = User.new(id: 1)
      allow(User).to receive_message_chain(:friendly, :find).and_return(user)
      controller.params[:id] = "1"
      allow(controller).to receive(:authorize_user!).and_return(true)
      allow(user).to receive(:deactivate!)
      allow(controller).to receive(:redirect_to)
      allow(SecurityMailer).to receive(:account_deactivated).and_raise(StandardError)
      controller.send(:deactivate)
    end

    it "covers mailer failure in suspend" do
      user = User.new(id: 1)
      allow(User).to receive_message_chain(:friendly, :find).and_return(user)
      controller.params[:id] = "1"
      allow(controller).to receive(:require_super_admin!).and_return(true)
      allow(user).to receive(:suspend!)
      allow(controller).to receive(:current_user).and_return(user)
      allow(controller).to receive(:redirect_to)
      allow(SecurityMailer).to receive(:account_suspended).and_raise(StandardError)
      controller.send(:suspend)
    end
  end
end
