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

  def update?
    return false unless show?

    user.admin? || user.super_admin? || owner_of_organization?(record.organization)
  end

  def destroy?
    update?
  end

  def archive?
    update?
  end

  def unarchive?
    update?
  end

  def restore_archived?
    update?
  end

  def soft_delete?
    update?
  end

  def restore_deleted?
    update?
  end

  def purge?
    return false unless update?
    return false unless record.respond_to?(:deleted?) && record.deleted?

    true
  end

  def duplicate?
    show? && (user.admin? || user.super_admin? || owner_of_organization?(record.organization))
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      current = user.respond_to?(:current_organization) ? user.current_organization : nil
      admin = user.present? && user.admin?
      super_admin = user.present? && user.super_admin?
      privileged = admin || super_admin

      return scope.where(organization_id: current.id) if current.present? && privileged

      return scope.all if privileged

      ids = current.present? ? [ current.id ] : (user&.organization_ids || [])
      scope.where(organization_id: ids)
    end
  end

  private

  def owner_of_organization?(organization)
    return false unless user.present? && organization

    Membership.exists?(user: user, organization: organization, role: "owner")
  end
end
