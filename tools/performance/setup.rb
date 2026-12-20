require "digest"
require "fileutils"
require "tmpdir"

# Official Node SHASUMS256 and GitHub release asset digests, in Node, k6, Toxiproxy order.
checksums = {
  "darwin-arm64" => %w[
    a729e07b7a04780eaf657544ab0a6d6c25a64a06f835cbc4caf50d9fe4126e14
    5715745adf4e5ebc92965b26b7785e54e685a370466448cb587b383330a24f20
    21e5d0cbfc4af6e9967f617ee7a1645fa26181220fee3961630311a8de14705c
  ],
  "darwin-amd64" => %w[
    584e8ea7a28ae61bd74d550c23883026b6febf7c0def35588a0ff62128875272
    e4ab42bf4546fb13d54008dee1d018a37ff74f74536da27496c12cc1dfedfd59
    d41cf6ce269a3ea113461e54139881f901955ed11dabb60861217b69a4c8176f
  ],
  "linux-amd64" => %w[
    dde10a3a9dc4b3a942ecd0aef322dd9ed3ad869eebe7988cfba8101efd6ea937
    5a5ecf23529ccf93135bc7e5b0c1cd5126ecf5f2672e22eed1556a0ab74abb87
    bf529e8bb9a05cd293f45a3f1d0aa66ff9469680dcdca7e0ebeae21f1b83de89
  ],
  "linux-arm64" => %w[
    b6f6681e3560e4d61ffbcd6686e25640624276f4b6b28015647bbeee0fb9a5a8
    7bb415f59d81ad649a86f6da6b3e1bd2e4e64e84909deef13e9bca70608abccb
    9a7e2db359153772f26f9382adf5cd7305ee9d4cb2d4956922b5df38fe16c37e
  ]
}

os = RUBY_PLATFORM[/darwin|linux/]
cpu = { "arm64" => "arm64", "aarch64" => "arm64", "x86_64" => "amd64" }[RbConfig::CONFIG["host_cpu"]]
platform = "#{os}-#{cpu}"
hashes = checksums.fetch(platform) { abort "Unsupported performance platform #{platform}" }
node = "node-v24.24.0-#{platform.sub('amd64', 'x64')}"
k6 = "k6-v2.4.0-#{platform.sub('darwin', 'macos')}"
cache = File.expand_path("../../tmp/performance-bin", __dir__)
FileUtils.mkdir_p(cache)
Dir.chdir(cache) do
  sources = {
    "node.tgz" => "https://nodejs.org/dist/v24.24.0/#{node}.tar.gz",
    "k6.zip" => "https://github.com/grafana/k6/releases/download/v2.4.0/#{k6}.#{os == 'darwin' ? 'zip' : 'tar.gz'}",
    "toxiproxy-server" => "https://github.com/Shopify/toxiproxy/releases/download/v2.13.0/toxiproxy-server-#{platform}"
  }
  sources.each_with_index do |(file, url), index|
    next if File.file?(file) && Digest::SHA256.file(file).hexdigest == hashes[index]

    puts "Downloading #{File.basename(url)}"
    Dir.mktmpdir(nil, cache) do |dir|
      dest = File.join(dir, file)
      system("curl", "--proto", "=https", "-fsSL", "--max-time", "180", "--retry", "2", "-o", dest, url, exception: true)
      abort "Checksum failed for #{file}" unless Digest::SHA256.file(dest).hexdigest == hashes[index]
      File.rename(dest, file)
    end
  end
  File.chmod(0o755, "toxiproxy-server")
  system("tar", "-xzf", "node.tgz", exception: true) unless File.executable?("#{node}/bin/node")
  unless File.executable?("#{k6}/k6")
    command = os == "darwin" ? %w[unzip -qo k6.zip] : %w[tar -xzf k6.zip]
    system(*command, exception: true)
  end
  ENV["PATH"] = [ "#{cache}/#{node}/bin", "#{cache}/#{k6}", cache, ENV.fetch("PATH") ].join(File::PATH_SEPARATOR)
end

def install_packages(dir)
  lock = Digest::SHA256.file("#{dir}/package-lock.json").hexdigest
  stamp = "#{dir}/node_modules/.installed-lock"
  return if File.file?(stamp) && File.read(stamp) == lock

  system("npm", "ci", "--prefix", dir, "--ignore-scripts", "--no-fund", "--no-audit", exception: true)
  File.write(stamp, lock)
end

install_packages(__dir__)
