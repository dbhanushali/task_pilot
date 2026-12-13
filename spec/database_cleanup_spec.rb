RSpec.describe "RSpec database isolation" do
  def visible_on_another_connection?
    id = create(:user).id
    Thread.new do
      User.connection_pool.with_connection { User.exists?(id) }
    end.value
  end

  it "isolates ordinary examples in a transaction" do
    expect(visible_on_another_connection?).to be(false)
  end

  it "makes committed setup visible to worker connections", :committed_db do
    expect(visible_on_another_connection?).to be(true)
  end

  context "with Capybara", type: :feature do
    it "keeps rack_test transactional", driver: :rack_test do
      expect(visible_on_another_connection?).to be(false)
    end

    it "makes setup visible to the browser server", driver: :selenium do
      expect(visible_on_another_connection?).to be(true)
    end
  end
end
