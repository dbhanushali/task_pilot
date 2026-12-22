RSpec.describe TaskPilot::TestDatabase do
  let(:database) { "task_pilot_test" }
  let(:actual_database) { database }
  let(:stored_environment) { "test" }
  let(:connection) do
    instance_double(ActiveRecord::ConnectionAdapters::PostgreSQLAdapter, select_value: actual_database, tables: [ "records" ])
  end
  let(:metadata) { instance_double(ActiveRecord::InternalMetadata, table_exists?: true) }
  let(:db_config) { instance_double(ActiveRecord::DatabaseConfigurations::UrlConfig, adapter: "postgresql", database: database) }
  let(:pool) { instance_double(ActiveRecord::ConnectionAdapters::ConnectionPool, db_config: db_config, internal_metadata: metadata) }

  before do
    allow(pool).to receive(:with_connection).and_yield(connection)
    allow(metadata).to receive(:[]).with(:environment).and_return(stored_environment)
  end

  it "accepts a matching database marked as test" do
    expect { described_class.verify!(pool) }.not_to raise_error
  end

  context "when the configured database has a non-test name" do
    let(:database) { "task_pilot_production" }

    it "rejects the target before opening a connection" do
      expect { described_class.verify!(pool) }.to raise_error(described_class::UnsafeTarget, /ends in _test/)
      expect(pool).not_to have_received(:with_connection)
    end
  end

  context "when the connected database differs from the test target" do
    let(:actual_database) { "task_pilot_production" }

    it "rejects the connection" do
      expect { described_class.verify!(pool) }.to raise_error(described_class::UnsafeTarget, /differs/)
    end
  end

  context "when a test-named database was marked as production" do
    let(:stored_environment) { "production" }

    it "rejects the target" do
      expect { described_class.verify!(pool) }.to raise_error(described_class::UnsafeTarget, /did not mark as test/)
    end
  end

  context "when a nonempty database has no environment marker" do
    let(:stored_environment) { nil }

    it "rejects the target" do
      expect { described_class.verify!(pool) }.to raise_error(described_class::UnsafeTarget, /did not mark as test/)
    end
  end

  context "when metadata table does not exist and the database is empty" do
    let(:metadata) { instance_double(ActiveRecord::InternalMetadata, table_exists?: false) }
    let(:connection) do
      instance_double(ActiveRecord::ConnectionAdapters::PostgreSQLAdapter, select_value: actual_database, tables: [])
    end

    it "accepts the target" do
      expect { described_class.verify!(pool) }.not_to raise_error
    end
  end
end
