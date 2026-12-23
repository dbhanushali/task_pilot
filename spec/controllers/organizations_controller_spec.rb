RSpec.describe OrganizationsController, type: :controller do
  let(:user) do
    instance_double(User, id: 1, admin?: true, super_admin?: false, organization_ids: [ 1 ],
      current_organization: instance_double(Organization, id: 1), accessible_organizations: [])
  end

  before do
    allow(controller).to receive(:enforce_active_session)
    allow(controller).to receive(:user_signed_in?).and_return(true)
    allow(controller).to receive(:current_user).and_return(user)
    allow(controller).to receive(:dashboard_path).and_return("/dashboard")
    allow(controller).to receive(:organizations_path).and_return("/organizations")
    allow(controller).to receive(:login_path).and_return("/login")
  end

  describe "require_authentication" do
    it "redirects signed-out users" do
      allow(controller).to receive(:require_authentication).and_call_original
      allow(controller).to receive(:user_signed_in?).and_return(false)
      get :index
      expect(response).to redirect_to("/login")
    end
  end

  describe "GET index" do
    it "renders the organization list" do
      get :index
      expect(response).to have_http_status(:ok)
    end
  end

  describe "POST switch" do
    before do
      allow(user).to receive(:switch_current_organization!)
      allow(user).to receive(:current_organization).and_return(instance_double(Organization, id: 2))
    end

    it "switches by id" do
      post :switch, params: { id: 2 }
      expect(user).to have_received(:switch_current_organization!).with("2")
      expect(response).to redirect_to("/dashboard")
    end

    it "switches by organization_id" do
      post :switch, params: { organization_id: 3 }
      expect(user).to have_received(:switch_current_organization!).with("3")
      expect(response).to redirect_to("/dashboard")
    end

    it "redirects to a safe redirect path" do
      post :switch, params: { id: 2, redirect_to: "/areas" }
      expect(response).to redirect_to("/areas")
    end

    it "handles inaccessible organizations" do
      allow(user).to receive(:switch_current_organization!).and_raise(ArgumentError)
      allow(user).to receive(:current_organization).and_return(nil)
      post :switch, params: { id: 999 }
      expect(response).to redirect_to("/organizations")
    end

    it "handles a missing current organization after switching" do
      allow(user).to receive(:current_organization).and_return(nil)
      post :switch, params: { id: 2 }
      expect(response).to redirect_to("/dashboard")
    end

    it "handles missing organizations" do
      allow(user).to receive(:switch_current_organization!).and_raise(ActiveRecord::RecordNotFound)
      post :switch, params: { id: 999 }
      expect(response).to redirect_to("/organizations")
    end
  end
end
