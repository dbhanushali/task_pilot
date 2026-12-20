class UserPolicy < ApplicationPolicy
  def index?
    user.present? && (user.admin? || user.has_permission?("users:read"))
  end

  def show?
    user.present? && (user.id == record.id || user.admin?)
  end

  def update?
    user.present? && (user.id == record.id || user.admin?)
  end

  def destroy?
    user.present? && user.super_admin?
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.all if user&.admin?

      scope.where(id: user&.id)
    end
  end
end
