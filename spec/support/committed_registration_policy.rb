RSpec.shared_context "committed registration policy" do
  # Worker connections need to see the same publication before the race starts.
  self.use_transactional_tests = false

  let!(:publication) { create(:registration_policy_publication) }

  # The example's cleanup removes dependent acceptances first.
  append_after { publication.destroy! }
end
