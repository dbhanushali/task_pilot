RSpec.describe TaskPilot::Identity::EmailUniqueness do
  let(:connection) { ActiveRecord::Base.connection }
  let(:table) { "legacy_users_probe" }

  before do
    connection.create_table(table) { |t| t.string :email }
  end

  after do
    connection.drop_table(table, if_exists: true)
  end

  def insert(email)
    connection.execute("INSERT INTO #{table} (email) VALUES (#{connection.quote(email)})")
  end

  it "accepts distinct canonical addresses, including plus tags" do
    insert("ada@example.com")
    insert("ada+work@example.com")
    insert("grace@example.com")

    expect { described_class.verify!(connection, table: table) }.not_to raise_error
  end

  it "reports a canonical collision without exposing the addresses" do
    insert("ada@example.com")
    insert("  ADA@Example.com  ")

    expect { described_class.verify!(connection, table: table) }
      .to raise_error(described_class::Conflict) { |error|
        expect(error.message).to include("2")
        expect(error.message).to include("1")
        expect(error.message).not_to include("ada")
        expect(error.message).not_to include("Example")
      }
  end

  it "counts blank addresses as unsafe" do
    insert(nil)
    insert("   ")
    insert("grace@example.com")

    expect { described_class.verify!(connection, table: table) }
      .to raise_error(described_class::Conflict, /2 blank/)
  end

  it "counts addresses longer than the supported limit as unsafe" do
    insert("#{"a" * 250}@example.com")

    expect { described_class.verify!(connection, table: table) }
      .to raise_error(described_class::Conflict, /1 over/)
  end

  it "ignores a table that does not exist yet" do
    expect { described_class.verify!(connection, table: "missing_users_probe") }.not_to raise_error
  end
end
