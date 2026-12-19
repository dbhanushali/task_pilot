RSpec.describe "Rails registration", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let!(:publication) { create(:registration_policy_publication) }
  let(:previous_publication) { create(:registration_policy_publication, :previous) }
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:password) { "synthetic browser passphrase" }
  let(:attributes) do
    { name: "Asha Pilot", organization_name: "Pilot Workspace", email: "asha+signup@example.test",
      password: password, password_confirmation: password, terms_accepted: "1", privacy_acknowledged: "1",
      policy_revision: publication.revision }
  end

  before { allow(Rails).to receive(:cache).and_return(cache) }

  it "redirects an authenticated visitor from registration to the dashboard" do
    user = User.create!(name: "Asha Pilot", email: "asha+authenticated@example.test", password: password,
      confirmed_at: Time.current)
    post "/api/v1/sessions", params: { email: user.email, password: password }.to_json,
      headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:ok)

    get "/register"
    expect(response).to redirect_to("/dashboard")
    expect(response).to have_http_status(:see_other)
  end

  def submit(values = attributes)
    post "/register", params: values
  end

  it "queues only the committed development preview on signup and eligible resend", :committed_db do
    allow(Rails.env).to receive(:development?).and_return(true)
    allow(RegistrationDeliveryJob).to receive(:perform_later)
    submit
    expect(response).to have_http_status(:see_other)
    first = RegistrationDelivery.sole
    expect(RegistrationDeliveryJob).to have_received(:perform_later).with(first.id).once
    submit
    post "/register/resend", params: { email: attributes[:email] }
    expect(RegistrationDeliveryJob).to have_received(:perform_later).once
    travel 61.seconds do
      post "/register/resend", params: { email: attributes[:email] }
      expect(first.reload.revoked_at).to be_present
      expect(RegistrationDeliveryJob).to have_received(:perform_later).with(RegistrationDelivery.last.id).once
    end
  end

  it "links separately to the exact approved policies and refuses a replaced publication" do
    get "/register"
    expect(response).to have_http_status(:ok)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.headers["Referrer-Policy"]).to eq("same-origin")
    links = Nokogiri::HTML(response.body).css("a").select { |link| link["href"].start_with?("/register/policies/") }
    expect(links.map(&:text)).to include(a_string_including(publication.terms_version), a_string_including(publication.privacy_version))

    %w[terms privacy].zip([ publication.terms_text, publication.privacy_text ]).each do |kind, policy_text|
      get "/register/policies/#{kind}/#{publication.id}"
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/plain")
      expect(response.headers["Referrer-Policy"]).to eq("no-referrer")
      expect(response.body).to eq(policy_text)
    end
    get "/register/policies/terms/#{previous_publication.id}"
    expect(response).to have_http_status(:precondition_failed)
  end

  it "gives new and repeated submissions the same check-email response and one pending identity" do
    expect { submit }.to change(User, :count).by(1).and change(RegistrationDelivery, :count).by(1)
    expect(response).to have_http_status(:see_other)
    expect(response.headers["Set-Cookie"]).to be_nil
    location = response.location
    follow_redirect!
    expect(response.body).to include("Verification email sent")
    expect(response.body).not_to include(attributes[:email], password)
    message = Nokogiri::HTML(response.body).at_css("main").to_html

    expect { submit(attributes.merge(email: attributes[:email].upcase)) }.not_to change(User, :count)
    expect(response).to have_http_status(:see_other)
    expect(response.location).to eq(location)
    follow_redirect!
    expect(Nokogiri::HTML(response.body).at_css("main").to_html).to eq(message)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(User.sole).to be_registration_pending
    expect(RegistrationDelivery.count).to eq(1)
  end

  it "validates on the server and preserves safe fields without reflecting credentials" do
    expect do
      submit(attributes.merge(name: " <em>Pilot</em> ", password_confirmation: "wrong synthetic confirmation",
        terms_accepted: "true", privacy_acknowledged: [ "1" ]))
    end.not_to change(User, :count)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.headers["Referrer-Policy"]).to eq("same-origin")
    form = Nokogiri::HTML(response.body)
    expect(form.at_css("#name")["value"]).to eq(" <em>Pilot</em> ")
    expect(form.at_css("#email")["value"]).to eq(attributes[:email])
    expect(response.body).not_to include(password, "wrong synthetic confirmation", "<em>Pilot</em>")
    %w[password_confirmation terms_accepted privacy_acknowledged].each do |field|
      expect(form.at_css("##{field}")["aria-invalid"]).to eq("true")
      expect(form.at_css("##{field}-error").text).to be_present
    end
  end

  it "explains screening and enforces the same Unicode boundaries as JSON" do
    get "/register"
    form = Nokogiri::HTML(response.body)
    expect(form.at_css("#password-policy").text).to include("8 to 128 characters", "512 UTF-8 bytes")
    expect(form.at_css("#password")["aria-describedby"]).to eq("password-policy")
    expect(form.at_css("#password")["maxlength"]).to be_nil
    [ "Qwerty123456789", "é" * 15, "SpringField" ].each do |weak|
      expect { submit(attributes.merge(password: weak, password_confirmation: weak)) }.not_to change(User, :count)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).not_to include(weak)
      form = Nokogiri::HTML(response.body)
      expect(form.at_css("#password-error").text).to include("too common")
      expect(form.at_css("#password")["aria-describedby"].split).to contain_exactly("password-error", "password-policy")
    end
    phrase = "🌿" * 127 + "🌲"
    submit(attributes.merge(password: phrase + "a", password_confirmation: phrase + "a"))
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).not_to include(phrase)
    expect { submit(attributes.merge(password: phrase, password_confirmation: phrase)) }.to change(User, :count).by(1)
    expect(response).to have_http_status(:see_other)
  end

  it "rejects extra fields and malformed names without changing memberships" do
    expect { submit(attributes.merge(role: "owner", name: [ "Synthetic" ])) }.not_to change(Membership, :count)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Check the registration fields")
  end

  it "requires the displayed revision and asks for fresh acceptance when it changes" do
    [ attributes.except(:policy_revision), attributes.merge(policy_revision: previous_publication.revision) ].each do |values|
      expect { submit(values) }.not_to change(User, :count)
      expect(response).to have_http_status(:precondition_failed)
      expect(response.headers["Referrer-Policy"]).to eq("same-origin")
      expect(response.body).to include("Review the current terms and privacy notice")
      expect(Nokogiri::HTML(response.body).css("input[type=checkbox][checked]")).to be_empty
    end
  end

  it "disables the form and new submissions without approved documents" do
    publication.update!(withdrawn_at: Time.current)
    get "/register"
    expect(response).to have_http_status(:service_unavailable)
    expect(response.body).not_to include("<form")
    expect { submit }.not_to change(User, :count)
    expect(response).to have_http_status(:service_unavailable)
    get "/register/policies/terms/#{publication.id}"
    expect(response).to have_http_status(:service_unavailable)
  end

  it "rejects query strings before serving or processing a signup form" do
    get "/register?token=private-value"
    expect(response).to have_http_status(:bad_request)
    expect(response.headers["Referrer-Policy"]).to eq("no-referrer")
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.body).not_to include("private-value")
    expect(response.body).not_to include("<form")
    head "/register//?email=private-value"
    expect(response).to have_http_status(:bad_request)
    expect { post "/register/?password=private-value", params: attributes }.not_to change(User, :count)
    expect(response).to have_http_status(:bad_request)
    expect(response.headers["Referrer-Policy"]).to eq("no-referrer")
  end

  it "rejects an oversized signup form before Rails parses its parameters" do
    expect(Registration::Signup).not_to receive(:call)
    expect { post "/register", params: "name=#{'a' * (16 * 1024)}" }.not_to change(User, :count)
    expect(response).to have_http_status(:content_too_large)
    expect(response.media_type).to eq("text/plain")
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.headers["Referrer-Policy"]).to eq("no-referrer")
  end

  it "bounds form streams whose declared length is absent or inaccurate" do
    transport = TaskPilot::RegistrationTransport.new(-> { raise "oversized data reached Rails" })
    [ nil, "5" ].each do |length|
      code, _, content = transport.call(
        "REQUEST_METHOD" => "POST", "PATH_INFO" => "/register", "QUERY_STRING" => "",
        "CONTENT_TYPE" => "application/x-www-form-urlencoded", "CONTENT_LENGTH" => length,
        "rack.input" => StringIO.new("name=#{'a' * (16 * 1024)}")
      )
      expect(code).to eq(413)
      expect(content.join).to include("too large")
    end

    broken = instance_double(StringIO)
    allow(broken).to receive(:read).and_raise(IOError, "upstream details")
    code, _, content = transport.call(
      "REQUEST_METHOD" => "POST", "PATH_INFO" => "/register", "QUERY_STRING" => "",
      "CONTENT_TYPE" => "application/x-www-form-urlencoded", "CONTENT_LENGTH" => "5", "rack.input" => broken
    )
    expect(code).to eq(413)
    expect(content.join).not_to include("upstream details")
  end

  it "requires a trusted origin even with a valid form token" do
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    get "/register"
    token = Nokogiri::HTML(response.body).at_css("form input[name=authenticity_token]")["value"]
    values = attributes.merge(authenticity_token: token)
    %w[null https://external.example.test].each do |origin|
      expect { post "/register", params: values, headers: { "HTTP_ORIGIN" => origin } }.not_to change(User, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end
    post "/register", params: values, headers: { "HTTP_ORIGIN" => request.base_url }
    expect(response).to have_http_status(:see_other)
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  it "rejects a browser POST without an authentic CSRF token when protection is enabled" do
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    expect { submit }.not_to change(User, :count)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.headers["Cache-Control"]).to eq("no-store")
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  it "shares the same source budget with JSON and fails closed when the store is down" do
    stub_const("Registration::AbuseLimit::SOURCE_LIMIT", 1)
    freeze_time do
      submit
      expect(response).to have_http_status(:see_other)
      post "/api/v1/registrations", params: {}.to_json, headers: { "CONTENT_TYPE" => "application/json" }
      expect(response).to have_http_status(:too_many_requests)
      submit
      expect(response).to have_http_status(:too_many_requests)
      expect(response.headers.fetch("Retry-After").to_i).to be_positive
    end

    allow(cache).to receive(:increment).and_return(nil)
    expect { submit }.not_to change(User, :count)
    expect(response).to have_http_status(:service_unavailable)
  end

  it "returns a generic error and rolls back if writing the delivery fails" do
    allow(RegistrationDelivery).to receive(:issue!).and_raise("private failure detail")
    expect { submit }.not_to change(User, :count)
    expect(response).to have_http_status(:internal_server_error)
    expect(response.body).not_to include("private failure detail", password, attributes[:email])
  end
end
