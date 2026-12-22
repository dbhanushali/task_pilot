#!/usr/bin/env ruby
require "uri"
require "cgi"
require_relative "../config/environment"

abort "Backup/restore test must run in the test environment." unless Rails.env.test?

config = ActiveRecord::Base.connection_db_config
database = config.database.to_s
abort "Refusing to back up a non-test database: #{database}" unless database.end_with?("_test")

database_url = URI.parse(config.url)
host = database_url.host.presence || "127.0.0.1"
port = (database_url.port || 5432).to_s
user = CGI.unescape(database_url.user.to_s)
password = CGI.unescape(database_url.password.to_s)
restore_database = "#{database}_restore_test"
dump_file = Rails.root.join("tmp", "backup_restore_test.dump")
env = { "PGPASSWORD" => password }

system(env, "pg_dump", "-h", host, "-p", port, "-U", user, "-Fc", "--no-owner", "--no-privileges", "-f", dump_file.to_s, database, exception: true)
system(env, "psql", "-h", host, "-p", port, "-U", user, "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-c", "DROP DATABASE IF EXISTS #{restore_database};", exception: true)
system(env, "psql", "-h", host, "-p", port, "-U", user, "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-c", "CREATE DATABASE #{restore_database};", exception: true)
system(env, "pg_restore", "-h", host, "-p", port, "-U", user, "--no-owner", "--no-privileges", "-d", restore_database, dump_file.to_s, exception: true)
system(env, "psql", "-h", host, "-p", port, "-U", user, "-d", restore_database, "-v", "ON_ERROR_STOP=1", "-c", "SELECT count(*) AS table_count FROM pg_tables WHERE schemaname = 'public';", exception: true)
system(env, "psql", "-h", host, "-p", port, "-U", user, "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-c", "DROP DATABASE IF EXISTS #{restore_database};", exception: true)
File.delete(dump_file) if File.exist?(dump_file)
puts "Backup/restore test passed for #{database}."
