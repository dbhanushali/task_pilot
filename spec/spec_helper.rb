if ENV["COVERAGE"] == "1"
  require "simplecov"

  SimpleCov.start "rails" do
    cover "{app,lib}/**/*.rb"
    enable_coverage :branch
    coverage :line, minimum: 90
    merging false
  end
end
