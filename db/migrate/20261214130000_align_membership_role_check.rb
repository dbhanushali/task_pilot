# PostgreSQL stores check-constraint text verbatim. Databases created before
# 20261213120200 was written in its current form hold the IN (...) spelling,
# which dumps as role::text = ANY (ARRAY[...]) instead of the OR spelling a
# fresh migration produces. Re-create the same constraint with the OR spelling
# so every database and db/schema.rb agree.
class AlignMembershipRoleCheck < ActiveRecord::Migration[8.1]
  # Validation must not run while writes are blocked by an open DDL transaction.
  disable_ddl_transaction!

  def up
    align "role = 'owner' OR role = 'member'"
  end

  def down
    align "role IN ('owner', 'member')"
  end

  private

  def align(expression)
    remove_check_constraint :memberships, name: "memberships_role_known"
    add_check_constraint :memberships, expression, name: "memberships_role_known", validate: false
    validate_check_constraint :memberships, name: "memberships_role_known"
  end
end
