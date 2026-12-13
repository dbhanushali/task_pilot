class AddRegistrationPolicyEvidence < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :password_digest, :string

    create_table :registration_policy_publications do |t|
      t.string :terms_version, null: false
      t.text :terms_text, null: false
      t.string :privacy_version, null: false
      t.text :privacy_text, null: false
      t.datetime :approved_at, null: false
      t.boolean :current, null: false, default: false
      t.timestamps

      t.index :current, unique: true, where: "current", name: "index_registration_policy_publications_current"
    end

    create_table :registration_policy_acceptances do |t|
      t.references :user, null: false, index: false, foreign_key: { on_delete: :restrict }
      t.references :registration_policy_publication, null: false,
        index: { name: "index_registration_policy_acceptances_publication" }, foreign_key: { on_delete: :restrict }
      t.string :kind, null: false
      t.string :document_version, null: false
      t.datetime :accepted_at, null: false
      t.timestamps

      t.index %i[user_id registration_policy_publication_id kind], unique: true, name: "index_registration_policy_acceptances_event"
      t.check_constraint "kind = 'terms' OR kind = 'privacy'", name: "registration_policy_acceptances_kind_known"
    end
  end
end
