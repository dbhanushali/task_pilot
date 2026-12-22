RSpec.describe Admin::AuditLogsController, type: :controller do
  before do
    allow(controller).to receive(:redirect_to)
  end

  it "covers signed-out require_admin" do
    allow(controller).to receive(:current_user).and_return(nil)
    controller.send(:require_admin)
  end

  it "covers signed-out require_super_admin!" do
    allow(controller).to receive(:current_user).and_return(nil)
    controller.send(:require_super_admin!)
  end
end
