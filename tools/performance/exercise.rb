require "net/http"
require "puma"
require "socket"
require_relative "support"

module Performance
  HOST = "127.0.0.1"
  REPORT = "tmp/reports/performance"

  def self.port
    TCPServer.open(HOST, 0) { |socket| socket.addr[1] }
  end

  def self.post(client, path, data)
    result = client.post(path, data.to_json, "Content-Type" => "application/json")
    raise "Toxiproxy configuration failed (#{result.code})" unless result.is_a?(Net::HTTPSuccess)
  end

  def self.with_proxy(origin, profile)
    control = port
    pid = Process.spawn("toxiproxy-server", "-host", HOST, "-port", control.to_s, out: "tmp/performance-proxy.log", err: [ :child, :out ])
    client = Net::HTTP.new(HOST, control, nil)
    client.open_timeout = client.read_timeout = 3
    50.times do
      break if client.get("/version").is_a?(Net::HTTPSuccess)
    rescue Errno::ECONNREFUSED
      sleep 0.1
    end
    address = "#{HOST}:#{port}"
    post(client, "/proxies", { name: "rails", listen: address, upstream: origin })
    post(client, "/proxies/rails/toxics", { type: "latency", stream: "downstream", attributes: { latency: profile.fetch("latencyMs") } })
    %w[downstream upstream].each do |direction|
      rate = profile.fetch(direction == "downstream" ? "downloadKbps" : "uploadKbps")
      post(client, "/proxies/rails/toxics", { type: "bandwidth", stream: direction, attributes: { rate: rate / 8 } })
    end
    yield address
  ensure
    if pid
      Process.kill("TERM", pid) if Process.waitpid(pid, Process::WNOHANG).nil?
      Process.waitpid(pid) rescue nil
    end
  end

  def self.exercise
    name = ENV.fetch("PERFORMANCE_DATABASE")
    abort "Refusing unsafe target" unless Rails.env.test? && name.match?(/\Atask_pilot_perf_[a-f0-9]{12}_test\z/) &&
      ActiveRecord::Base.connection.select_value("SELECT current_database()") == name && RegistrationMailer.delivery_method == :test

    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    ActionController::Base.allow_forgery_protection = true
    RegistrationPolicyPublication.create!(terms_version: "perf-v1", terms_text: "Synthetic terms for performance tests",
      privacy_version: "perf-v1", privacy_text: "Synthetic privacy notice for performance tests", approved_at: Time.current, current: true)
    profile = JSON.parse(File.read("tools/performance/profile.json"))
    paths(profile.fetch("paths") + [ profile.fetch("repeatPath") ])
    iterations = profile.fetch("iterations")
    raise "Invalid API iteration count" unless iterations.is_a?(Integer) && iterations.between?(2, 100)
    server = Puma::Server.new(Rails.application)
    server.add_tcp_listener(HOST, 0)
    server.run
    address = "#{HOST}:#{server.connected_ports.fetch(0)}"
    env = { "NO_PROXY" => HOST, "no_proxy" => HOST, "K6_NO_USAGE_REPORT" => "true",
      "HTTP_PROXY" => nil, "HTTPS_PROXY" => nil, "http_proxy" => nil, "https_proxy" => nil }
    system(env, "node", "tools/performance/mobile.mjs", "http://#{address}", exception: true)
    with_proxy(address, profile) do |slow|
      { "direct" => address, "slow" => slow }.each do |label, endpoint|
        system(env, "k6", "run", "--quiet", "--no-usage-report", "-e", "BASE=http://#{endpoint}", "-e", "LABEL=#{label}",
          "tools/performance/api.js", exception: true)
        metrics = JSON.parse(File.read("#{REPORT}/#{label}.json"))
        check_api!(metrics, iterations + profile.fetch("paths").length, profile.fetch("maxApiMs"))
        check_proxy!(metrics.fetch("minimumMs")) if label == "slow"
      end
    end
    raise "Signup failed" unless User.where(registration_pending: true).count == 1
    puts "Performance checks passed. Reports in #{REPORT}"
  ensure
    server&.stop(true)
  end
end

Performance.exercise
