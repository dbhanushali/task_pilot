RSpec.describe "Canonical email uniqueness across connections", type: :model do
  # Real uniqueness races need separate committed connections, so this group
  # opts out of transactional fixtures and cleans up explicitly.
  self.use_transactional_tests = false

  it "lets the database pick exactly one winner between concurrent case variants" do
    gate = Queue.new
    address = build(:user).email
    addresses = [ address, "  #{address.upcase}  " ]
    inserted = Queue.new

    threads = addresses.map do |email|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          gate.pop
          begin
            # Bypass validations so the unique index is the only arbiter.
            inserted << ActiveRecord::Base.connection.select_value(<<~SQL)
              INSERT INTO users (name, email, created_at, updated_at)
              VALUES ('Racer', #{ActiveRecord::Base.connection.quote(email)}, now(), now())
              RETURNING id
            SQL
            :created
          rescue ActiveRecord::RecordNotUnique
            :rejected
          end
        end
      end
    end

    addresses.size.times { gate << :go }
    expect(threads.map(&:value)).to contain_exactly(:created, :rejected)
    expect(User.where("email IN (?)", addresses).count).to eq(1)
  ensure
    threads&.each(&:join)
    User.where(id: inserted.pop).delete_all until inserted.empty?
  end
end
