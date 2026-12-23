require "swagger_helper"

RSpec.describe "Areas contract", type: :request do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }

  before do
    allow(Rails).to receive(:cache).and_return(cache)
    Role.ensure_defaults!
  end

  def sign_in(email)
    post "/api/v1/sessions", params: { email: email, password: password }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
  end

  path "/api/v1/areas" do
    get "List areas" do
      tags "Areas"
      produces "application/json"
      response "200", "listed" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Admin", email: "areas-list@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          sign_in(admin.email)
        end
        schema type: :object
        run_test!
      end
    end

    post "Create area" do
      tags "Areas"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "201", "created" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Admin", email: "areas-create@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          organization = create(:organization)
          sign_in(admin.email)
        end
        let(:payload) { { area: { organization_id: Organization.last.id, name: "Health", weight: 1 } } }
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/areas/{id}" do
    parameter name: :id, in: :path, type: :integer
    get "Show area" do
      tags "Areas"
      produces "application/json"
      response "200", "shown" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Admin", email: "areas-show@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          organization = create(:organization)
          area = create(:area, organization: organization, name: "Health")
          sign_in(admin.email)
        end
        let(:id) { Area.last.id }
        schema type: :object
        run_test!
      end
    end
  end
end
