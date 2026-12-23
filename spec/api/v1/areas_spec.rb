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

  path "/api/v1/areas/merge" do
    post "Merge areas" do
      tags "Areas"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "merged" do
        before do
          admin = User.create!(name: "Admin", email: "areas-merge-collection@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          organization = create(:organization)
          @target = create(:area, organization: organization, name: "Target")
          @source = create(:area, organization: organization, name: "Source")
          sign_in(admin.email)
        end
        let(:payload) { { target_id: @target.id, source_ids: [ @source.id ] } }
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
          admin = User.create!(name: "Admin", email: "areas-show@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          organization = create(:organization)
          create(:area, organization: organization, name: "Health")
          sign_in(admin.email)
        end
        let(:id) { Area.last.id }
        schema type: :object
        run_test!
      end
    end

    put "Update area" do
      tags "Areas"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "updated" do
        before do
          admin = User.create!(name: "Admin", email: "areas-update-put@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          organization = create(:organization)
          create(:area, organization: organization, name: "Health")
          sign_in(admin.email)
        end
        let(:id) { Area.last.id }
        let(:payload) { { area: { name: "Updated", weight: 2 } } }
        schema type: :object
        run_test!
      end
    end

    patch "Update area" do
      tags "Areas"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "updated" do
        before do
          admin = User.create!(name: "Admin", email: "areas-update-patch@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          organization = create(:organization)
          create(:area, organization: organization, name: "Health")
          sign_in(admin.email)
        end
        let(:id) { Area.last.id }
        let(:payload) { { area: { name: "Updated", weight: 2 } } }
        schema type: :object
        run_test!
      end
    end

    delete "Delete area" do
      tags "Areas"
      produces "application/json"
      response "200", "deleted" do
        before do
          admin = User.create!(name: "Admin", email: "areas-delete@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          organization = create(:organization)
          create(:area, organization: organization, name: "Health")
          sign_in(admin.email)
        end
        let(:id) { Area.last.id }
        schema type: :object
        run_test!
      end
    end
  end

  %w[archive unarchive restore restore_archived soft_delete restore_deleted recover].each do |action|
    path "/api/v1/areas/{id}/#{action}" do
      parameter name: :id, in: :path, type: :integer
      post action.titleize do
        tags "Areas"
        consumes "application/json"
        produces "application/json"
        parameter name: :payload, in: :body, required: true, schema: { type: :object }
        response "200", "ok" do
          before do
            admin = User.create!(name: "Admin", email: "areas-#{action}@example.test", password: password, confirmed_at: Time.current)
            admin.roles << Role.find_by(name: "admin")
            organization = create(:organization)
            area = create(:area, organization: organization, name: "Health")
            area.archive! if %w[unarchive restore restore_archived].include?(action)
            area.soft_delete! if %w[restore_deleted recover].include?(action)
            sign_in(admin.email)
          end
          let(:id) { Area.with_deleted.last.id }
          let(:payload) { {} }
          schema type: :object
          run_test!
        end
      end
    end
  end

  %w[purge permanent permanently_delete].each do |action|
    path "/api/v1/areas/{id}/#{action}" do
      parameter name: :id, in: :path, type: :integer
      post action.titleize do
        tags "Areas"
        consumes "application/json"
        produces "application/json"
        parameter name: :payload, in: :body, required: true, schema: { type: :object }
        response "200", "ok" do
          before do
            admin = User.create!(name: "Admin", email: "areas-#{action}@example.test", password: password, confirmed_at: Time.current)
            admin.roles << Role.find_by(name: "admin")
            organization = create(:organization)
            area = create(:area, organization: organization, name: "Health")
            area.soft_delete!
            sign_in(admin.email)
          end
          let(:id) { Area.with_deleted.last.id }
          let(:payload) { {} }
          schema type: :object
          run_test!
        end
      end
    end
  end

  path "/api/v1/areas/{id}/permanent" do
    parameter name: :id, in: :path, type: :integer
    delete "Permanent delete" do
      tags "Areas"
      produces "application/json"
      response "200", "ok" do
        before do
          admin = User.create!(name: "Admin", email: "areas-permanent-delete@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          organization = create(:organization)
          area = create(:area, organization: organization, name: "Health")
          area.soft_delete!
          sign_in(admin.email)
        end
        let(:id) { Area.with_deleted.last.id }
        schema type: :object
        run_test!
      end
    end
  end

  %w[duplicate copy].each do |action|
    path "/api/v1/areas/{id}/#{action}" do
      parameter name: :id, in: :path, type: :integer
      post action.titleize do
        tags "Areas"
        consumes "application/json"
        produces "application/json"
        parameter name: :payload, in: :body, required: true, schema: { type: :object }
        response "201", "created" do
          before do
            admin = User.create!(name: "Admin", email: "areas-#{action}@example.test", password: password, confirmed_at: Time.current)
            admin.roles << Role.find_by(name: "admin")
            organization = create(:organization)
            create(:area, organization: organization, name: "Health")
            sign_in(admin.email)
          end
          let(:id) { Area.last.id }
          let(:payload) { {} }
          schema type: :object
          run_test!
        end
      end
    end
  end

  path "/api/v1/areas/{id}/merge" do
    parameter name: :id, in: :path, type: :integer
    post "Merge into area" do
      tags "Areas"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: { type: :object }
      response "200", "merged" do
        before do
          admin = User.create!(name: "Admin", email: "areas-merge-member@example.test", password: password, confirmed_at: Time.current)
          admin.roles << Role.find_by(name: "admin")
          organization = create(:organization)
          @target = create(:area, organization: organization, name: "Target")
          @source = create(:area, organization: organization, name: "Source")
          sign_in(admin.email)
        end
        let(:id) { @target.id }
        let(:payload) { { source_ids: [ @source.id ] } }
        schema type: :object
        run_test!
      end
    end
  end
end
