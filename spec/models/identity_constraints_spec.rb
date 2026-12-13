RSpec.describe "Identity schema constraints" do
  let(:connection) { ActiveRecord::Base.connection }

  # PostgreSQL normalizes casts and parentheses in an index expression.
  def normalized(expression)
    expression.gsub("::text", "").gsub(/[()]/, "").squeeze(" ").strip
  end

  it "keeps one canonical unique key on users independent of organizations" do
    index = connection.indexes(:users).find { |candidate| candidate.name == "index_users_on_canonical_email" }

    expect(index).to be_present
    expect(index.unique).to be(true)
    # An expression index reports its expression as one string, not a column list.
    expression = index.columns.is_a?(Array) ? index.columns.first : index.columns
    expect(normalized(expression))
      .to eq(normalized(TaskPilot::Identity::EmailUniqueness::CANONICAL_SQL))
    expect(User.column_names).not_to include("organization_id")
  end

  it "requires a name and email on users" do
    nulls = connection.columns(:users).to_h { |column| [ column.name, column.null ] }

    expect(nulls).to include("name" => false, "email" => false)
  end

  it "requires a name on organizations" do
    nulls = connection.columns(:organizations).to_h { |column| [ column.name, column.null ] }

    expect(nulls).to include("name" => false)
  end

  it "requires both membership ends and a role" do
    nulls = connection.columns(:memberships).to_h { |column| [ column.name, column.null ] }

    expect(nulls).to include("user_id" => false, "organization_id" => false, "role" => false)
  end

  it "indexes the membership unique pair and the organization lookup" do
    indexes = connection.indexes(:memberships).index_by(&:name)

    expect(indexes.fetch("index_memberships_on_user_id_and_organization_id").unique).to be(true)
    expect(indexes.fetch("index_memberships_on_user_id_and_organization_id").columns)
      .to eq(%w[user_id organization_id])
    expect(indexes.fetch("index_memberships_on_organization_id").columns).to eq([ "organization_id" ])
  end

  it "declares foreign keys that restrict deletion" do
    foreign_keys = connection.foreign_keys(:memberships).to_h { |key| [ key.to_table, key.on_delete ] }

    expect(foreign_keys).to eq("users" => :restrict, "organizations" => :restrict)
  end
end
