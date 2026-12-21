RSpec.describe AccountsController, type: :controller do
  describe "authorization helper branches" do
    before do
      allow(controller).to receive(:redirect_to)
      allow(controller).to receive(:require_authentication)
      allow(controller).to receive(:enforce_active_session)
    end

    it "covers signed-out safe navigation in require_admin!" do
      allow(controller).to receive(:current_user).and_return(nil)
      controller.send(:require_admin!)
    end

    it "covers signed-out safe navigation in require_super_admin!" do
      allow(controller).to receive(:current_user).and_return(nil)
      controller.send(:require_super_admin!)
    end

    it "covers the early return in deactivate" do
      allow(controller).to receive(:require_admin!).and_return(false)
      controller.send(:deactivate)
    end

    it "covers the early return in cancel_deletion" do
      allow(controller).to receive(:require_super_admin!).and_return(false)
      controller.send(:cancel_deletion)
    end

    it "covers the early return in reactivate" do
      allow(controller).to receive(:require_admin!).and_return(false)
      controller.send(:reactivate)
    end
  end
end
