RSpec.describe Api::V1::RolesController, type: :controller do
  before do
    Role.ensure_defaults!
    @user = create(:user)
    @user.roles << Role.find_by(name: "super_admin")
    permission = Permission.find_or_create_by!(name: "roles:destroy", resource: "roles", action: "destroy")
    Role.find_by(name: "super_admin").grant(permission)
    allow(controller).to receive(:user_signed_in?).and_return(true)
    allow(controller).to receive(:current_user).and_return(@user)
    allow(Session).to receive(:find_active).and_return(instance_double(Session, touch!: true))
  end

  it "handles a failed destroy" do
    role = Role.create!(name: "doomed")
    allow_any_instance_of(Role).to receive(:destroy!).and_raise(ActiveRecord::RecordNotDestroyed.new)
    delete :destroy, params: { id: role.id }
    expect(response).to have_http_status(:unprocessable_content)
  end
end
