require "set"

module TaskPilot
  class FingerprintedAssetCache
    def initialize(app, prefix, manifest_path)
      @app = app
      @assets = if manifest_path.file?
        Propshaft::Manifest.from_path(manifest_path).transform_values do |entry|
          "#{prefix}/#{entry.digested_path}"
        end.values.to_set
      else
        Set.new
      end
    end

    def call(env)
      status, headers, body = @app.call(env)
      if [ 200, 206, 304 ].include?(status) && @assets.include?(env["PATH_INFO"])
        headers = headers.merge("cache-control" => "public, max-age=31536000, immutable")
      end
      [ status, headers, body ]
    end
  end
end
