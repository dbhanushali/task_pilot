RSpec.describe "Swagger documentation", type: :request do
  it "publishes every v1 operation with a JSON success schema" do
    get "/api-docs/v1/openapi.json"
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("application/json")
    document = JSON.parse(response.body)
    expect(document.fetch("openapi")).to eq("3.0.3")
    paths = document.fetch("paths")
    routes = Rails.application.routes.routes.filter_map do |route|
      path = route.path.spec.to_s.sub("(.:format)", "")
      path = path.gsub(":id", "{id}").sub(":document", "{document}")
      [ path, route.verb.downcase ] if path.start_with?("/api/v1/")
    end
    http_verbs = %w[get post put patch delete head options]
    expect(paths.flat_map { |path, verbs| verbs.keys.select { |verb| http_verbs.include?(verb) }.map { |verb| [ path, verb ] } }).to match_array(routes)
    routes.each do |path, verb|
      operation = paths.fetch(path).fetch(verb)
      success_statuses = operation.fetch("responses").keys.select { |status| status.to_i.between?(200, 299) }
      success_status = success_statuses.min
      success = operation.fetch("responses").fetch(success_status)
      expect(success.dig("content", "application/json", "schema")).to be_present
      expect(operation.dig("requestBody", "required")).to be(true) if verb == "post"
    end
    signup = paths.fetch("/api/v1/registrations").fetch("post")
    expect(signup.fetch("parameters")).to include(hash_including("name" => "If-Match", "required" => true))
    expect(document.dig("components", "schemas", "Signup", "required")).to match_array(Registration::Input::REQUIRED_FIELDS)
    expect(document.dig("components", "schemas", "Credentials", "required")).to match_array(%w[email password])
    expect(response.body).not_to include("Fixture terms", "Fixture privacy", "synthetic test passphrase")
    expect(response.body).not_to match(/\b[0-9a-f]{48}\.[0-9a-f]{64}\b/)
  end
end
