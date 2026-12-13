RSpec.describe "Canonical email uniqueness across connections", :committed_db, type: :model do
  it "lets the database pick exactly one winner between concurrent case variants" do
    gate = Queue.new
    address = build(:user).email
    addresses = [ address, "  #{address.upcase}  " ]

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
  end
end
