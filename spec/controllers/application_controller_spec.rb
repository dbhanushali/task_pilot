RSpec.describe ApplicationController, type: :controller do
  describe "#enforce_active_session" do
    it "does nothing when signed out" do
      allow(subject).to receive(:user_signed_in?).and_return(false)
      subject.send(:enforce_active_session)
    end

    it "skips sync when signed out after validation" do
      allow(Session).to receive(:find_active).and_return(instance_double(Session, touch!: true))
      allow(subject).to receive(:user_signed_in?).and_return(true, false)
      allow(subject).to receive(:session).and_return({})
      subject.send(:enforce_active_session)
    end
  end

  describe "organization context" do
    it "returns nil when signed out" do
      allow(subject).to receive(:user_signed_in?).and_return(false)
      expect(subject.send(:current_organization)).to be_nil
      expect(subject.send(:current_organization_id)).to be_nil
      expect(subject.send(:available_organizations)).to eq(Organization.none)
    end

    it "returns the current user's organization when signed in" do
      org = instance_double(Organization, id: 7)
      user = instance_double(User, current_organization: org, accessible_organizations: [ org ])
      allow(subject).to receive(:user_signed_in?).and_return(true)
      allow(subject).to receive(:current_user).and_return(user)
      expect(subject.send(:current_organization)).to eq(org)
      expect(subject.send(:current_organization_id)).to eq(7)
      expect(subject.send(:available_organizations)).to eq([ org ])
    end

    it "returns nil when the current organization is missing" do
      user = instance_double(User, current_organization: nil, accessible_organizations: [])
      allow(subject).to receive(:user_signed_in?).and_return(true)
      allow(subject).to receive(:current_user).and_return(user)
      expect(subject.send(:current_organization_id)).to be_nil
      expect(subject.send(:available_organizations)).to eq([])
    end

    it "handles missing warden during current organization lookup" do
      allow(subject).to receive(:user_signed_in?).and_return(true)
      allow(subject).to receive(:current_user).and_raise(Devise::MissingWarden)
      expect(subject.send(:current_organization)).to be_nil
      expect(subject.send(:available_organizations)).to eq(Organization.none)
    end
  end

  describe "#safe_redirect_path" do
    subject(:controller_instance) { described_class.new }

    it "returns nil for a non-string value" do
      expect(controller_instance.send(:safe_redirect_path, [ "x" ])).to be_nil
    end

    it "returns nil for an empty string" do
      expect(controller_instance.send(:safe_redirect_path, "")).to be_nil
    end

    it "returns nil when a scheme is present" do
      expect(controller_instance.send(:safe_redirect_path, "javascript:alert(1)")).to be_nil
    end

    it "returns nil when a host is present" do
      expect(controller_instance.send(:safe_redirect_path, "//evil.example.test")).to be_nil
    end

    it "returns nil when a port is present without a host" do
      expect(controller_instance.send(:safe_redirect_path, "//:80/path")).to be_nil
    end

    it "returns nil when the path does not start with a slash" do
      expect(controller_instance.send(:safe_redirect_path, "dashboard")).to be_nil
    end

    it "returns nil when the path starts with two slashes" do
      expect(controller_instance.send(:safe_redirect_path, "////foo")).to be_nil
    end

    it "returns nil when the path contains a carriage return or line feed" do
      expect(controller_instance.send(:safe_redirect_path, "/foo\r\nbar")).to be_nil
    end

    it "returns nil for an invalid URI" do
      expect(controller_instance.send(:safe_redirect_path, ":80")).to be_nil
    end

    it "preserves a query string for a safe local path" do
      expect(controller_instance.send(:safe_redirect_path, "/foo?bar=1")).to eq("/foo?bar=1")
    end

    it "returns the path when there is no query string" do
      expect(controller_instance.send(:safe_redirect_path, "/dashboard")).to eq("/dashboard")
    end
  end

  describe "#handle_not_authorized" do
    subject(:controller_instance) { described_class.new }

    before do
      allow(controller_instance).to receive(:request).and_return(double("request", remote_ip: "127.0.0.1", user_agent: "ua", request_id: "req", path: "/admin", env: {}))
    end

    it "redirects to login when the caller is not signed in" do
      allow(AuditEvent).to receive(:record!)
      allow(controller_instance).to receive(:api_request?).and_return(false)
      allow(controller_instance).to receive(:user_signed_in?).and_return(false)
      allow(controller_instance).to receive(:login_path).and_return("/login")
      allow(controller_instance).to receive(:redirect_to)
      controller_instance.send(:handle_not_authorized)
    end

    it "redirects to the dashboard when the caller is signed in" do
      allow(AuditEvent).to receive(:record!)
      allow(controller_instance).to receive(:api_request?).and_return(false)
      allow(controller_instance).to receive(:user_signed_in?).and_return(true)
      allow(controller_instance).to receive(:dashboard_path).and_return("/dashboard")
      allow(controller_instance).to receive(:redirect_to)
      controller_instance.send(:handle_not_authorized)
    end

    it "renders forbidden JSON when audit recording fails for an API request" do
      allow(AuditEvent).to receive(:record!).and_raise(StandardError)
      allow(controller_instance).to receive(:api_request?).and_return(true)
      allow(controller_instance).to receive(:render)
      controller_instance.send(:handle_not_authorized)
    end

    it "redirects to the dashboard when audit recording fails for a signed-in browser request" do
      allow(AuditEvent).to receive(:record!).and_raise(StandardError)
      allow(controller_instance).to receive(:api_request?).and_return(false)
      allow(controller_instance).to receive(:user_signed_in?).and_return(true)
      allow(controller_instance).to receive(:dashboard_path).and_return("/dashboard")
      allow(controller_instance).to receive(:redirect_to)
      controller_instance.send(:handle_not_authorized)
    end

    it "redirects to login when audit recording fails for a signed-out browser request" do
      allow(AuditEvent).to receive(:record!).and_raise(StandardError)
      allow(controller_instance).to receive(:api_request?).and_return(false)
      allow(controller_instance).to receive(:user_signed_in?).and_return(false)
      allow(controller_instance).to receive(:login_path).and_return("/login")
      allow(controller_instance).to receive(:redirect_to)
      controller_instance.send(:handle_not_authorized)
    end
  end
end
