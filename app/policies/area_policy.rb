class AreaPolicy < ApplicationPolicy
  def index?
    user.present? && (user.admin? || user.super_admin? || user.organization_ids.any?)
  end

  def show?
    return false unless user.present?
    return true if user.admin? || user.super_admin?

    user.organization_ids.include?(record.organization_id)
  end

  def create?
    return false unless user.present?
    return true if user.admin? || user.super_admin?

    organization = record.organization
    return false unless organization

    membership = Membership.find_by(user: user, organization: organization)
    membership&.role == "owner"
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.all if user&.admin? || user&.super_admin?

      scope.where(organization_id: user&.organization_ids || [])
    end
  end
end
