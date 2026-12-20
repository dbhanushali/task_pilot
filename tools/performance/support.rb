require "uri"

module Performance
  def self.database_url(source, name)
    uri = URI.parse(source)
    raise ArgumentError unless %w[postgresql postgres].include?(uri.scheme) && name.match?(/\Atask_pilot_perf_[a-f0-9]{12}_test\z/)
    if URI.decode_www_form(uri.query.to_s).any? { |key, _| %w[database dbname url service].include?(key.downcase) }
      raise ArgumentError, "Database name overrides are not permitted"
    end
    uri.path = "/#{name}"
    uri.to_s
  end

  def self.paths(list)
    unless list.is_a?(Array) && list.size.between?(1, 30) && list.all? { |path| path.is_a?(String) && path.match?(%r{\A/api/v1/[a-z0-9_-]+(?:/[a-z0-9_-]+)*\z}) }
      raise ArgumentError, "Use only versioned local API paths"
    end
    list.uniq
  end

  def self.check_proxy!(milliseconds)
    raise "Missing expected proxy latency" unless milliseconds.is_a?(Numeric) && milliseconds >= 100
  end

  def self.check_api!(report, expected, budget)
    unless report["requests"] == expected && report["failed"] == 0 && report["checksFailed"] == 0 &&
        report["p95Ms"].is_a?(Numeric) && report["p95Ms"].between?(0, budget)
      raise "API measurements incomplete or over budget"
    end
  end
end
