class AddWithdrawnAtToRegistrationPolicyPublications < ActiveRecord::Migration[8.1]
  def change
    add_column :registration_policy_publications, :withdrawn_at, :datetime
  end
end
