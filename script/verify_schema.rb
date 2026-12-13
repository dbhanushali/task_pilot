require "stringio"

pool = ActiveRecord::Base.connection_pool
schema = Rails.root.join("db/schema.rb")

if schema.file? || pool.migration_context.migrations.any?
  abort "Primary migrations require a checked-in db/schema.rb. Run bin/rails db:migrate in development." unless schema.file?

  migrated_schema = StringIO.new
  ActiveRecord::SchemaDumper.dump(pool, migrated_schema)
  unless migrated_schema.string == schema.read
    abort "db/schema.rb differs from the migrated test database. Run bin/rails db:migrate db:schema:dump in development and review the diff."
  end
end
