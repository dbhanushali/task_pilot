RSpec.describe "Canonical email uniqueness across connections", type: :model do
  # Real uniqueness races need separate committed connections, so this group
  # opts out of transactional fixtures and cleans up explicitly.
  self.use_transactional_tests = false

  before { cleanup }
  after { cleanup }

  def cleanup
    Membership.delete_all
    Organization.delete_all
    User.delete_all
  end

  it "lets the database pick exactly one winner between concurrent case variants" do
    gate = Queue.new
    outcomes = Queue.new
    addresses = [ "Engineer@Example.com", "  engineer@example.com  " ]

    threads = addresses.map do |email|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          gate.pop
          begin
            # Bypass validations so the unique index is the only arbiter.
            ActiveRecord::Base.connection.execute(<<~SQL)
              INSERT INTO users (name, email, created_at, updated_at)
              VALUES ('Racer', #{ActiveRecord::Base.connection.quote(email)}, now(), now())
            SQL
            outcomes << :created
          rescue ActiveRecord::RecordNotUnique
            outcomes << :rejected
          end
        end
      end
    end

    addresses.size.times { gate << :go }
    threads.each(&:join)

    expect(User.count).to eq(1)
    expect(addresses.size.times.map { outcomes.pop }).to contain_exactly(:created, :rejected)
  end
end
