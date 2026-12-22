class Api::V1::RegistrationsController < Api::V1::RegistrationBaseController
  def create
    revision = request.headers["If-Match"]
    if revision.blank?
      return render_error(:precondition_required, "policy_revision_required", "Supply the displayed policy revision.")
    end

    result = Registration::Signup.call(attributes, revision: revision)
    case result.status
    when :accepted
      AuditEvent.record!(
        action: "registration_submitted",
        category: "authentication",
        result: "success",
        ip_address: request.remote_ip,
        user_agent: request.user_agent,
        request_id: request.request_id
      ) rescue nil
      render_accepted
    when :invalid
      render_error(:unprocessable_content, "invalid_input", "Check the registration fields.", fields: result.errors)
    when :stale_policy
      render_error(:precondition_failed, "policy_changed", "Review the current terms and privacy notice.")
    when :policies_unavailable
      policies_unavailable
    when :delivery_unavailable
      delivery_unavailable
    else
      raise "Unknown registration result"
    end
  end
end
