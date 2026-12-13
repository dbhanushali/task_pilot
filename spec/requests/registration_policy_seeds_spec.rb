RSpec.describe "Registration policy seeds", type: :request do
  def seed
    load Rails.root.join("db/seeds.rb")
  end

  it "keeps registration closed outside development when policies are missing" do
    expect { seed }.not_to change(RegistrationPolicyPublication, :count)
    get "/register"
    expect(response).to have_http_status(:service_unavailable)
    expect(response.body).not_to include("<form")
  end

  it "never seeds a database with a non-development marker" do
    allow(Rails.env).to receive(:development?).and_return(true)
    expect { seed }.not_to change(RegistrationPolicyPublication, :count)
  end

  context "with development seeds enabled" do
    before do
      allow(Rails.env).to receive(:development?).and_return(true)
      metadata = ActiveRecord::Base.connection_pool.internal_metadata
      allow(ActiveRecord::Base.connection_pool).to receive(:internal_metadata).and_return(metadata)
      allow(metadata).to receive(:[]).with(:environment).and_return("development")
    end

    it "provides one local example pair for the HTML and JSON registration flows" do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      expect { 2.times { seed } }.to change(RegistrationPolicyPublication, :count).by(1)
      publication = RegistrationPolicyPublication.current!
      expect(publication.terms_text).to start_with("Development only")
      expect(publication.privacy_text).to start_with("Development only")
      get "/register"
      expect(response).to have_http_status(:ok)
      form = Nokogiri::HTML(response.body).at_css("form[action='/register']")
      expect(form.at_css("input[name=policy_revision]")["value"]).to eq(publication.revision)
      expect(form.css("input[type=checkbox][checked]")).to be_empty

      get "/api/v1/registrations/policies"
      expect(response).to have_http_status(:ok)
      expect(response.headers["ETag"]).to eq(publication.revision)
    rescue SystemExit
      raise "Registration must return an HTTP response without terminating the process"
    end

    it "respects an intentionally inactive policy catalog" do
      previous = create(:registration_policy_publication, :previous)
      expect { seed }.not_to change(RegistrationPolicyPublication, :count)
      expect(previous.reload.current).to be(false)
      expect { RegistrationPolicyPublication.current! }.to raise_error(RegistrationPolicyPublication::Unavailable)
    end
  end
end
