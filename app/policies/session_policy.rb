class SessionPolicy < ApplicationPolicy
  def index?
    user.present? && record.user_id == user.id
  end

  def destroy?
    user.present? && (record.user_id == user.id || user.admin?)
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.all if user&.admin?

      scope.where(user_id: user&.id)
    end
  end
end
