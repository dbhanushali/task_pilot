class Api::V1::AuthenticatedBaseController < Api::V1::BaseController
  include Devise::Controllers::Helpers

  before_action :require_authentication

  private

  attr_reader :current_user_record

  def require_authentication
    unless user_signed_in?
      render_error(:unauthorized, "authentication_required", "Sign in to continue.") and return
    end

    record = Session.find_active(session[:current_session_id], session[:current_session_token])
    if record.nil? && session[:current_session_id].blank? && session[:current_session_token].blank?
      record, raw_token = Session.create_for(current_user, request)
      session[:current_session_id] = record.id
      session[:current_session_token] = raw_token
    end

    unless record
      sign_out(:user)
      reset_session
      render_error(:unauthorized, "session_expired", "Your session has expired.") and return
    end

    record.touch!
  end

  def authorize(record, action = nil)
    action ||= "#{action_name}?"
    policy = policy(record)
    raise ApplicationController::NotAuthorizedError unless policy.public_send(action)

    record
  end

  def policy(record)
    "#{record.class}Policy".constantize.new(current_user, record)
  end

  def recently_authenticated?
    record = Session.find_active(session[:current_session_id], session[:current_session_token])
    record.present? && record.created_at >= 15.minutes.ago
  end

  def policy_scope(scope)
    "#{scope.name}Policy::Scope".constantize.new(current_user, scope).resolve
  end

  rescue_from ApplicationController::NotAuthorizedError, with: :handle_not_authorized

  def handle_not_authorized
    render_error(:forbidden, "forbidden", "You are not authorized to perform this action.")
  end
end
