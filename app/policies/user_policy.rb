class UserPolicy < ApplicationPolicy
  def index?
    user.present? && (user.admin? || user.has_permission?("users:read"))
  end

  def show?
    return false unless user.present?
    return true if user.id == record.id || user.super_admin?
    return same_organization? if user.admin?

    false
  end

  def update?
    return false unless user.present?
    return true if user.id == record.id || user.super_admin?
    return same_organization? if user.admin?

    false
  end

  def destroy?
    user.present? && user.super_admin?
  end

  def same_organization?
    return true if user.organization_ids.empty? || record.organization_ids.empty?

    (user.organization_ids & record.organization_ids).any?
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.all if user&.super_admin?
      if user&.admin?
        return scope.all if user.organization_ids.empty?

        return scope.joins(:memberships).where(memberships: { organization_id: user.organization_ids }).distinct
      end

      scope.where(id: user&.id)
    end
  end
end
