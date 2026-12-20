require "swagger_helper"

RSpec.describe "Authorization contract", type: :request do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic login passphrase" }

  before { allow(Rails).to receive(:cache).and_return(cache) }

  path "/api/v1/me" do
    get "Current user" do
      tags "Authorization"
      produces "application/json"
      response "200", "current user" do
        before do
          Role.ensure_defaults!
          user = User.create!(name: "Asha", email: "asha@example.test", password: password, confirmed_at: Time.current)
          post "/api/v1/sessions", params: { email: user.email, password: password }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
        end
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/admin" do
    get "Admin check" do
      tags "Authorization"
      produces "application/json"
      response "200", "admin" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Admin", email: "admin@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          post "/api/v1/sessions", params: { email: admin.email, password: password }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
        end
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/users" do
    get "List users" do
      tags "Authorization"
      produces "application/json"
      response "200", "users" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Admin", email: "admin2@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          post "/api/v1/sessions", params: { email: admin.email, password: password }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
        end
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/users/{id}" do
    parameter name: :id, in: :path, type: :integer
    get "Show user" do
      tags "Authorization"
      produces "application/json"
      response "200", "user" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Admin", email: "admin3@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          target = User.create!(name: "Target", email: "target@example.test", password: password, confirmed_at: Time.current)
          post "/api/v1/sessions", params: { email: admin.email, password: password }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
          # store target id in a global-ish way via let? Instead use last user
        end
        let(:id) { User.where(email: "target@example.test").sole.id }
        schema type: :object
        run_test!
      end
    end

    put "Update user (PUT)" do
      tags "Authorization"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "updated" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Admin", email: "adminput@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          target = User.create!(name: "TargetPut", email: "targetput@example.test", password: password, confirmed_at: Time.current)
          post "/api/v1/sessions", params: { email: admin.email, password: password }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
        end
        let(:id) { User.where(email: "targetput@example.test").sole.id }
        let(:payload) { { user: { name: "Updated" } } }
        schema type: :object
        run_test!
      end
    end

    patch "Update user" do
      tags "Authorization"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "updated" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Admin", email: "admin4@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          target = User.create!(name: "Target2", email: "target2@example.test", password: password, confirmed_at: Time.current)
          post "/api/v1/sessions", params: { email: admin.email, password: password }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
        end
        let(:id) { User.where(email: "target2@example.test").sole.id }
        let(:payload) { { user: { name: "Updated" } } }
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/roles" do
    get "List roles" do
      tags "Authorization"
      produces "application/json"
      response "200", "roles" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Admin", email: "admin5@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          post "/api/v1/sessions", params: { email: admin.email, password: password }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
        end
        schema type: :object
        run_test!
      end
    end

    post "Create role" do
      tags "Authorization"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "201", "created" do
        before do
          Role.ensure_defaults!
          super_admin = User.create!(name: "Super", email: "super2@example.test", password: password, confirmed_at: Time.current)
          super_admin.roles << Role.find_by(name: "super_admin")
          permission = Permission.find_or_create_by!(name: "roles:create", resource: "roles", action: "create")
          Role.find_by(name: "super_admin").grant(permission)
          post "/api/v1/sessions", params: { email: super_admin.email, password: password }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
        end
        let(:payload) { { role: { name: "editor2", description: "Editor", permissions: [] } } }
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/roles/{id}" do
    parameter name: :id, in: :path, type: :integer
    get "Show role" do
      tags "Authorization"
      produces "application/json"
      response "200", "role" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Admin", email: "admin6@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          post "/api/v1/sessions", params: { email: admin.email, password: password }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
        end
        let(:id) { Role.find_by(name: "user").id }
        schema type: :object
        run_test!
      end
    end

    put "Update role (PUT)" do
      tags "Authorization"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "updated" do
        before do
          Role.ensure_defaults!
          super_admin = User.create!(name: "Super", email: "superput@example.test", password: password, confirmed_at: Time.current)
          super_admin.roles << Role.find_by(name: "super_admin")
          %w[roles:update].each do |name|
            permission = Permission.find_or_create_by!(name: name, resource: "roles", action: name.split(":").last)
            Role.find_by(name: "super_admin").grant(permission)
          end
          post "/api/v1/sessions", params: { email: super_admin.email, password: password }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
        end
        let(:id) { Role.create!(name: "editableput").id }
        let(:payload) { { role: { description: "Updated" } } }
        schema type: :object
        run_test!
      end
    end

    patch "Update role" do
      tags "Authorization"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "updated" do
        before do
          Role.ensure_defaults!
          super_admin = User.create!(name: "Super", email: "super3@example.test", password: password, confirmed_at: Time.current)
          super_admin.roles << Role.find_by(name: "super_admin")
          %w[roles:update].each do |name|
            permission = Permission.find_or_create_by!(name: name, resource: "roles", action: name.split(":").last)
            Role.find_by(name: "super_admin").grant(permission)
          end
          post "/api/v1/sessions", params: { email: super_admin.email, password: password }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
        end
        let(:id) { Role.create!(name: "editable").id }
        let(:payload) { { role: { description: "Updated" } } }
        schema type: :object
        run_test!
      end
    end

    delete "Delete role" do
      tags "Authorization"
      produces "application/json"
      response "200", "deleted" do
        before do
          Role.ensure_defaults!
          super_admin = User.create!(name: "Super", email: "super4@example.test", password: password, confirmed_at: Time.current)
          super_admin.roles << Role.find_by(name: "super_admin")
          %w[roles:destroy].each do |name|
            permission = Permission.find_or_create_by!(name: name, resource: "roles", action: name.split(":").last)
            Role.find_by(name: "super_admin").grant(permission)
          end
          post "/api/v1/sessions", params: { email: super_admin.email, password: password }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
        end
        let(:id) { Role.create!(name: "deletable").id }
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/permissions" do
    get "List permissions" do
      tags "Authorization"
      produces "application/json"
      response "200", "permissions" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Admin", email: "admin7@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          post "/api/v1/sessions", params: { email: admin.email, password: password }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
        end
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/role_assignments" do
    post "Assign role" do
      tags "Authorization"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "201", "assigned" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Admin", email: "admin8@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          target = User.create!(name: "Target3", email: "target3@example.test", password: password, confirmed_at: Time.current)
          post "/api/v1/sessions", params: { email: admin.email, password: password }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
        end
        let(:payload) do
          {
            role_assignment: {
              user_id: User.where(email: "target3@example.test").sole.id,
              role_id: Role.find_by(name: "admin").id
            }
          }
        end
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/role_assignments/{id}" do
    parameter name: :id, in: :path, type: :integer
    delete "Remove assignment" do
      tags "Authorization"
      produces "application/json"
      response "200", "removed" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Admin", email: "admin9@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          target = User.create!(name: "Target4", email: "target4@example.test", password: password, confirmed_at: Time.current)
          assignment = UserRole.create!(user: target, role: Role.find_by(name: "admin"))
          post "/api/v1/sessions", params: { email: admin.email, password: password }.to_json, headers: { "CONTENT_TYPE" => "application/json" }
        end
        let(:id) { UserRole.last.id }
        schema type: :object
        run_test!
      end
    end
  end
end
