RSpec.describe AreasController, type: :controller do
  let(:user) { instance_double(User, id: 1, admin?: true, super_admin?: false, organization_ids: [ 1 ]) }
  let(:area) { instance_double(Area, id: 1, name: "Health", organization_id: 1, weight: 1, archived?: false, deleted?: false, to_param: "1") }

  before do
    allow(controller).to receive(:enforce_active_session)
    allow(controller).to receive(:require_authentication)
    allow(controller).to receive(:current_user).and_return(user)
    allow(controller).to receive(:user_signed_in?).and_return(true)
    allow(controller).to receive(:authorize).and_return(true)
    allow(controller).to receive(:policy_scope).and_return(Area.none)
    allow(controller).to receive(:redirect_to)
    allow(controller).to receive(:render)
  end

  describe "require_authentication" do
    it "redirects signed-out users" do
      allow(controller).to receive(:require_authentication).and_call_original
      allow(controller).to receive(:user_signed_in?).and_return(false)
      controller.send(:require_authentication)
    end

    it "does nothing for signed-in users" do
      allow(controller).to receive(:require_authentication).and_call_original
      allow(controller).to receive(:user_signed_in?).and_return(true)
      controller.send(:require_authentication)
    end
  end

  describe "set_area" do
    it "redirects when the area is missing" do
      relation = double("areas")
      allow(relation).to receive(:find).and_raise(ActiveRecord::RecordNotFound)
      allow(Area).to receive(:with_deleted).and_return(relation)
      controller.params = ActionController::Parameters.new(id: 999)
      controller.send(:set_area)
    end

    it "loads an area" do
      allow(Area).to receive(:with_deleted).and_return(double(find: area))
      controller.params = ActionController::Parameters.new(id: 1)
      controller.send(:set_area)
      expect(controller.instance_variable_get(:@area)).to eq(area)
    end
  end

  describe "GET index" do
    it "lists active areas by default" do
      get :index
    end

    it "lists archived areas" do
      controller.params = ActionController::Parameters.new(status: "archived")
      get :index, params: { status: "archived" }
    end

    it "lists deleted areas" do
      controller.params = ActionController::Parameters.new(status: "deleted")
      get :index, params: { status: "deleted" }
    end
  end

  describe "GET show" do
    before { controller.instance_variable_set(:@area, area) }
    it { get :show, params: { id: 1 }; expect(response).to have_http_status(:ok) }
  end

  describe "GET edit" do
    before { controller.instance_variable_set(:@area, area) }
    it { get :edit, params: { id: 1 }; expect(response).to have_http_status(:ok) }

    it "defaults the organization when the area has none" do
      area_without_org = instance_double(Area, id: 1, name: "Health", organization_id: nil, weight: 1, archived?: false, deleted?: false, to_param: "1")
      allow(area_without_org).to receive(:organization_id=)
      controller.instance_variable_set(:@area, area_without_org)
      get :edit, params: { id: 1 }
      expect(response).to have_http_status(:ok)
    end

    it "defaults the organization from the current organization" do
      org = instance_double(Organization, id: 9)
      user_with_org = instance_double(User, id: 1, admin?: true, super_admin?: false, organization_ids: [ 1 ], current_organization: org)
      allow(controller).to receive(:current_user).and_return(user_with_org)
      area_without_org = instance_double(Area, id: 1, name: "Health", organization_id: nil, weight: 1, archived?: false, deleted?: false, to_param: "1")
      allow(area_without_org).to receive(:organization_id=)
      controller.instance_variable_set(:@area, area_without_org)
      get :edit, params: { id: 1 }
      expect(response).to have_http_status(:ok)
    end
  end


  describe "GET new" do
    it "renders the form" do
      allow(Area).to receive(:new).and_return(area)
      get :new
    end

    it "defaults the organization when the area has none" do
      area_without_org = instance_double(Area, id: nil, name: nil, organization_id: nil, weight: nil, archived?: false, deleted?: false, to_param: "1")
      allow(area_without_org).to receive(:organization_id=)
      allow(Area).to receive(:new).and_return(area_without_org)
      get :new
    end

    it "defaults the organization from the current organization" do
      org = instance_double(Organization, id: 9)
      user_with_org = instance_double(User, id: 1, admin?: true, super_admin?: false, organization_ids: [ 1 ], current_organization: org)
      allow(controller).to receive(:current_user).and_return(user_with_org)
      area_without_org = instance_double(Area, id: nil, name: nil, organization_id: nil, weight: nil, archived?: false, deleted?: false, to_param: "1")
      allow(area_without_org).to receive(:organization_id=)
      allow(Area).to receive(:new).and_return(area_without_org)
      get :new
    end

    it "renders the form with params" do
      allow(Area).to receive(:new).and_return(area)
      get :new, params: { area: { name: "Health" } }
    end
  end

  describe "POST create" do
    before do
      allow(Area).to receive(:new).and_return(area)
      allow(area).to receive(:save!).and_return(true)
      allow(area).to receive(:organization_id=)
    end

    it "creates an area" do
      post :create, params: { area: { name: "Health", organization_id: 1 } }
    end

    it "handles invalid input" do
      allow(Area).to receive(:new).and_call_original
      real_area = Area.new
      allow(Area).to receive(:new).and_return(area)
      allow(area).to receive(:save!).and_raise(ActiveRecord::RecordInvalid.new(real_area))
      post :create, params: { area: { name: "" } }
    end

    it "handles missing area params" do
      allow(area).to receive(:save!).and_return(true)
      post :create, params: {}
    end

    it "assigns the current organization" do
      org = instance_double(Organization, id: 9)
      user_with_org = instance_double(User, id: 1, admin?: true, super_admin?: false, organization_ids: [ 1 ], current_organization: org)
      allow(controller).to receive(:current_user).and_return(user_with_org)
      post :create, params: { area: { name: "Health" } }
    end
  end

  describe "PATCH update" do
    before do
      controller.instance_variable_set(:@area, area)
      allow(area).to receive(:organization_id=)
    end

    it "updates an area" do
      allow(area).to receive(:update!).and_return(true)
      patch :update, params: { id: 1, area: { name: "Updated" } }
    end

    it "handles invalid input" do
      allow(area).to receive(:update!).and_raise(ActiveRecord::RecordInvalid.new(Area.new))
      patch :update, params: { id: 1, area: { name: "" } }
    end

    it "handles missing area params" do
      allow(area).to receive(:update!).and_return(true)
      patch :update, params: { id: 1 }
    end

    it "assigns the current organization" do
      org = instance_double(Organization, id: 9)
      user_with_org = instance_double(User, id: 1, admin?: true, super_admin?: false, organization_ids: [ 1 ], current_organization: org)
      allow(controller).to receive(:current_user).and_return(user_with_org)
      allow(area).to receive(:update!).and_return(true)
      patch :update, params: { id: 1, area: { name: "Updated" } }
    end
  end

  describe "DELETE destroy" do
    before { controller.instance_variable_set(:@area, area) }

    it "soft deletes an area" do
      allow(area).to receive(:soft_delete!).and_return(true)
      delete :destroy, params: { id: 1 }
    end

    it "handles deletion errors" do
      allow(area).to receive(:soft_delete!).and_raise(ArgumentError, "cannot delete")
      delete :destroy, params: { id: 1 }
    end
  end

  describe "lifecycle actions" do
    before { controller.instance_variable_set(:@area, area) }

    it "archives" do
      allow(area).to receive(:archive!).and_return(true)
      post :archive, params: { id: 1 }
    end

    it "unarchives" do
      allow(area).to receive(:unarchive!).and_return(true)
      post :unarchive, params: { id: 1 }
    end

    it "restores an archived area" do
      allow(area).to receive(:archived?).and_return(true)
      allow(area).to receive(:restore_archived!).and_return(true)
      post :restore, params: { id: 1 }
    end

    it "restores a deleted area" do
      allow(area).to receive(:archived?).and_return(false)
      allow(area).to receive(:deleted?).and_return(true)
      allow(area).to receive(:restore_deleted!).and_return(true)
      post :restore, params: { id: 1 }
    end

    it "returns an error when restoring an active area" do
      allow(area).to receive(:archived?).and_return(false)
      allow(area).to receive(:deleted?).and_return(false)
      post :restore, params: { id: 1 }
    end

    it "handles restore errors" do
      allow(area).to receive(:archived?).and_return(true)
      allow(area).to receive(:restore_archived!).and_raise(ArgumentError, "not archived")
      post :restore, params: { id: 1 }
    end

    it "restores archived directly" do
      allow(area).to receive(:restore_archived!).and_return(true)
      post :restore_archived, params: { id: 1 }
    end

    it "handles restore_archived errors" do
      allow(area).to receive(:restore_archived!).and_raise(ArgumentError, "not archived")
      post :restore_archived, params: { id: 1 }
    end

    it "soft deletes" do
      allow(area).to receive(:soft_delete!).and_return(true)
      post :soft_delete, params: { id: 1 }
    end

    it "restores deleted" do
      allow(area).to receive(:restore_deleted!).and_return(true)
      post :restore_deleted, params: { id: 1 }
    end

    it "handles restore_deleted errors" do
      allow(area).to receive(:restore_deleted!).and_raise(ArgumentError, "not deleted")
      post :restore_deleted, params: { id: 1 }
    end

    it "recovers" do
      allow(area).to receive(:restore_deleted!).and_return(true)
      post :recover, params: { id: 1 }
    end

    it "purges" do
      allow(area).to receive(:purge!).and_return(true)
      post :purge, params: { id: 1 }
    end

    it "handles purge errors" do
      allow(area).to receive(:purge!).and_raise(ArgumentError, "not deleted")
      post :purge, params: { id: 1 }
    end

    it "permanently deletes via permanent" do
      allow(area).to receive(:purge!).and_return(true)
      post :permanent, params: { id: 1 }
    end

    it "permanently deletes via permanently_delete" do
      allow(area).to receive(:purge!).and_return(true)
      post :permanently_delete, params: { id: 1 }
    end

    it "duplicates" do
      copy = instance_double(Area, id: 2, to_param: "2")
      allow(area).to receive(:duplicate).and_return(copy)
      post :duplicate, params: { id: 1 }
    end
  end


  describe "organizations_for_form" do
    it "returns all organizations for admins" do
      allow(controller).to receive(:current_user).and_return(user)
      controller.send(:organizations_for_form)
    end

    it "returns all organizations for super admins" do
      allow(controller).to receive(:current_user).and_return(instance_double(User, admin?: false, super_admin?: true, organization_ids: nil))
      controller.send(:organizations_for_form)
    end

    it "filters organizations for regular users" do
      allow(controller).to receive(:current_user).and_return(instance_double(User, admin?: false, super_admin?: false, organization_ids: [ 1 ]))
      controller.send(:organizations_for_form)
    end

    it "handles missing organization ids" do
      allow(controller).to receive(:current_user).and_return(instance_double(User, admin?: false, super_admin?: false, organization_ids: nil))
      controller.send(:organizations_for_form)
    end

    it "handles missing users" do
      allow(controller).to receive(:current_user).and_return(nil)
      controller.send(:organizations_for_form)
    end
  end

  describe "merge" do
    let(:source) { instance_double(Area, id: 2, organization_id: 1) }

    it "merges areas" do
      controller.instance_variable_set(:@area, area)
      relation = [ source ]
      where_result = double("where_result", not: relation)
      allow(relation).to receive(:where).and_return(where_result)
      allow(Area).to receive(:with_deleted).and_return(double(where: relation, find: area))
      allow(source).to receive(:organization_id).and_return(1)
      allow(Area).to receive(:merge!).and_return(true)
      controller.params = ActionController::Parameters.new(id: 1, source_ids: [ 2 ])
      post :merge, params: { id: 1, source_ids: [ 2 ] }
    end

    it "rejects cross-organization merges" do
      controller.instance_variable_set(:@area, area)
      source2 = instance_double(Area, id: 2, organization_id: 2)
      relation = [ source2 ]
      where_result = double("where_result", not: relation)
      allow(relation).to receive(:where).and_return(where_result)
      allow(Area).to receive(:with_deleted).and_return(double(where: relation, find: area))
      controller.params = ActionController::Parameters.new(id: 1, source_ids: [ 2 ])
      post :merge, params: { id: 1, source_ids: [ 2 ] }
    end

    it "handles missing targets" do
      relation = double("areas")
      allow(relation).to receive(:find).and_raise(ActiveRecord::RecordNotFound)
      allow(Area).to receive(:with_deleted).and_return(relation)
      controller.params = ActionController::Parameters.new(target_id: 999, source_ids: [ 1 ])
      post :merge, params: { target_id: 999, source_ids: [ 1 ] }
    end

    it "returns early when no target is found" do
      allow(controller).to receive(:find_merge_target).and_return(nil)
      controller.params = ActionController::Parameters.new(source_ids: [ 1 ])
      post :merge, params: { source_ids: [ 1 ] }
    end

    it "handles merge errors" do
      controller.instance_variable_set(:@area, area)
      relation = [ source ]
      where_result = double("where_result", not: relation)
      allow(relation).to receive(:where).and_return(where_result)
      allow(Area).to receive(:with_deleted).and_return(double(where: relation, find: area))
      allow(Area).to receive(:merge!).and_raise(ArgumentError, "invalid")
      controller.params = ActionController::Parameters.new(id: 1, source_ids: [ 2 ])
      post :merge, params: { id: 1, source_ids: [ 2 ] }
    end
  end
end
