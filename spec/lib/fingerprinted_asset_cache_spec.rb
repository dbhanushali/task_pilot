require "tempfile"

RSpec.describe TaskPilot::FingerprintedAssetCache do
  let(:app) { ->(_env) { [ 200, { "cache-control" => "no-cache" }, [ "asset" ] ] } }

  it "adds immutable caching only to manifest-listed paths" do
    Tempfile.create do |manifest|
      manifest.write({ "app.css" => { "digested_path" => "app-12345678.css" } }.to_json)
      manifest.flush
      request = Rack::MockRequest.new(described_class.new(app, "/assets", Pathname.new(manifest.path)))

      expect(request.get("/assets/app-12345678.css")["cache-control"]).to eq("public, max-age=31536000, immutable")
      expect(request.get("/assets/app-87654321.css")["cache-control"]).to eq("no-cache")
      expect(request.get("/robots.txt")["cache-control"]).to eq("no-cache")
    end
  end

  it "does not cache assets when the manifest is missing" do
    missing = Pathname.new("/tmp/task-pilot-missing-manifest-#{SecureRandom.hex(8)}")
    request = Rack::MockRequest.new(described_class.new(app, "/assets", missing))

    expect(request.get("/assets/app.css")["cache-control"]).to eq("no-cache")
  end
end
