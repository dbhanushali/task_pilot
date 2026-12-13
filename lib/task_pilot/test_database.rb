module TaskPilot
  module TestDatabase
    class UnsafeTarget < StandardError; end

    def self.verify!(pool = ActiveRecord::Base.connection_pool)
      expected_database = pool.db_config.database
      unless pool.db_config.adapter == "postgresql" && expected_database.to_s.match?(/\A[a-z0-9_]+_test\z/)
        raise UnsafeTarget, "The test database must be a PostgreSQL database whose name ends in _test. Check TEST_DATABASE_URL."
      end

      pool.with_connection do |connection|
        unless connection.select_value("SELECT current_database()") == expected_database
          raise UnsafeTarget, "The connected database differs from the configured test database."
        end

        metadata = pool.internal_metadata
        environment = metadata[:environment] if metadata.table_exists?
        if (environment && environment != "test") || (!environment && connection.tables.any?)
          raise UnsafeTarget, "The database contains data or metadata that Rails did not mark as test. Use a disposable test database."
        end
      end
    rescue ActiveRecord::NoDatabaseError
      # A verified test name may be created by db:create or db:prepare.
    end
  end
end
