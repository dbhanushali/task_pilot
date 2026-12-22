#!/usr/bin/env ruby
require "pathname"

errors = []
root = Pathname.new(File.expand_path("..", __dir__))

robots_path = root.join("public", "robots.txt")
unless robots_path.exist?
  errors << "public/robots.txt is missing"
else
  robots = robots_path.read
  errors << "public/robots.txt does not declare a Disallow rule" unless robots.match?(/^Disallow:/m)
end

layout_path = root.join("app", "views", "layouts", "application.html.erb")
layout = layout_path.read
errors << "application layout is missing a title" unless layout.include?("<title>")
errors << "application layout is missing a viewport meta tag" unless layout.include?('name="viewport"')

if errors.any?
  errors.each { |error| warn "SEO/AEO validation failed: #{error}" }
  exit 1
end

puts "SEO/AEO validation passed."
