RSpec.shared_context "committed registration policy" do
  # Worker connections need to see the same publication before the race starts.
  let!(:publication) { create(:registration_policy_publication) }
end
