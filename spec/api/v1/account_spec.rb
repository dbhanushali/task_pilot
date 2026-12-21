require "swagger_helper"

RSpec.describe "Account management contract", type: :request do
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

  path "/api/v1/account/deactivate" do
    post "Deactivate account" do
      tags "Account"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "deactivated" do
        before do
          Role.ensure_defaults!
          user = User.create!(name: "Admin", email: "deactivate@example.test", password: password, confirmed_at: Time.current)
          user.roles << Role.find_by(name: "admin")
          sign_in(user.email)
        end
        let(:payload) { {} }
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/account/reactivate" do
    post "Reactivate account" do
      tags "Account"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "reactivated" do
        before do
          Role.ensure_defaults!
          user = User.create!(name: "Admin", email: "reactivate@example.test", password: password, confirmed_at: Time.current)
          user.roles << Role.find_by(name: "admin")
          user.deactivate!
          sign_in(user.email)
        end
        let(:payload) { {} }
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/account/request_deletion" do
    post "Request account deletion" do
      tags "Account"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "requested" do
        before do
          user = User.create!(name: "User", email: "delete-request@example.test", password: password, confirmed_at: Time.current)
          sign_in(user.email)
        end
        let(:payload) { { password: password } }
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/account/confirm_deletion" do
    post "Confirm account deletion" do
      tags "Account"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "confirmed" do
        before do
          user = User.create!(name: "User", email: "delete-confirm@example.test", password: password, confirmed_at: Time.current)
          user.request_deletion!(password: password)
          sign_in(user.email)
        end
        let(:payload) { { password: password } }
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/account/cancel_deletion" do
    post "Cancel account deletion" do
      tags "Account"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "cancelled" do
        before do
          Role.ensure_defaults!
          user = User.create!(name: "Super", email: "delete-cancel@example.test", password: password, confirmed_at: Time.current)
          user.roles << Role.find_by(name: "super_admin")
          user.request_deletion!(password: password)
          sign_in(user.email)
        end
        let(:payload) { {} }
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/users/{id}/suspend" do
    parameter name: :id, in: :path, type: :integer
    post "Suspend user" do
      tags "Account"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "suspended" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Super", email: "admin-suspend@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "super_admin")
          target = User.create!(name: "Target", email: "target-suspend@example.test", password: password, confirmed_at: Time.current)
          sign_in(admin.email)
        end
        let(:id) { User.where(email: "target-suspend@example.test").sole.id }
        let(:payload) { { reason: "policy violation" } }
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/users/{id}/restore" do
    parameter name: :id, in: :path, type: :integer
    post "Restore user" do
      tags "Account"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "restored" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Super", email: "admin-restore@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "super_admin")
          target = User.create!(name: "Target", email: "target-restore@example.test", password: password, confirmed_at: Time.current)
          target.suspend!(by: admin)
          sign_in(admin.email)
        end
        let(:id) { User.where(email: "target-restore@example.test").sole.id }
        let(:payload) { {} }
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/users/{id}/purge" do
    parameter name: :id, in: :path, type: :integer
    post "Purge user" do
      tags "Account"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "purged" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Super", email: "admin-purge@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "super_admin")
          target = User.create!(name: "Target", email: "target-purge@example.test", password: password, confirmed_at: Time.current)
          target.request_deletion!(password: password)
          target.confirm_deletion!(password: password)
          sign_in(admin.email)
        end
        let(:id) { User.where(email: "target-purge@example.test").sole.id }
        let(:payload) { {} }
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/users/{id}/deactivate" do
    parameter name: :id, in: :path, type: :integer
    post "Deactivate user" do
      tags "Account"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "deactivated" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Admin", email: "admin-deactivate@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          target = User.create!(name: "Target", email: "target-deactivate@example.test", password: password, confirmed_at: Time.current)
          sign_in(admin.email)
        end
        let(:id) { User.where(email: "target-deactivate@example.test").sole.id }
        let(:payload) { {} }
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/users/{id}/reactivate" do
    parameter name: :id, in: :path, type: :integer
    post "Reactivate user" do
      tags "Account"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "reactivated" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Admin", email: "admin-reactivate@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          target = User.create!(name: "Target", email: "target-reactivate@example.test", password: password, confirmed_at: Time.current)
          target.deactivate!
          sign_in(admin.email)
        end
        let(:id) { User.where(email: "target-reactivate@example.test").sole.id }
        let(:payload) { {} }
        schema type: :object
        run_test!
      end
    end
  end

  path "/api/v1/users/{id}/cancel_deletion" do
    parameter name: :id, in: :path, type: :integer
    post "Cancel user deletion" do
      tags "Account"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "cancelled" do
        before do
          Role.ensure_defaults!
          admin = User.create!(name: "Super", email: "admin-cancel@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "super_admin")
          target = User.create!(name: "Target", email: "target-cancel@example.test", password: password, confirmed_at: Time.current)
          target.request_deletion!(password: password)
          sign_in(admin.email)
        end
        let(:id) { User.where(email: "target-cancel@example.test").sole.id }
        let(:payload) { {} }
        schema type: :object
        run_test!
      end
    end
  end
end
