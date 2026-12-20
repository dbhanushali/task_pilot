class RolePolicy < ApplicationPolicy
  def index?
    user.present? && user.has_permission?("roles:read")
  end

  def show?
    index?
  end

  def create?
    user.present? && user.has_permission?("roles:create") && user.super_admin?
  end

  def update?
    user.present? && user.has_permission?("roles:update") && user.super_admin?
  end

  def destroy?
    user.present? && user.has_permission?("roles:destroy") && user.super_admin? && !record.system?
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.all
    end
  end
end
