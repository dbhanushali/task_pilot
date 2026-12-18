class RegistrationDeliveryJob < ApplicationJob
  BATCH_SIZE = 25
  LEASE = 5.minutes
  RETRY_DELAY = 1.minute

  def perform(delivery_id = nil)
    return unless Registration::Readiness.worker_ready?
    return dispatch(delivery_id) if delivery_id

    RegistrationDelivery.ready(Time.current).order(:available_at, :id).limit(BATCH_SIZE).pluck(:id).each do |id|
      dispatch(id)
    end
  rescue *Registration::Readiness::CONFIGURATION_ERRORS => error
    Registration::Readiness.configuration_failure(error)
  end

  private

  def dispatch(id)
    now = Time.current
    claimed = RegistrationDelivery.ready(now).where(id: id).update_all(available_at: now + LEASE)
    return if claimed.zero?

    delivery = RegistrationDelivery.find(id)
    unless delivery.current_for?(delivery.user, Time.current)
      delivery.update!(revoked_at: Time.current)
      return
    end

    begin
      RegistrationMailer.deliver_record!(delivery)
    rescue *Registration::Readiness::CONFIGURATION_ERRORS
      raise
    rescue Net::SMTPFatalError
      # A permanent message rejection after the sender check is specific to this intent.
      Rails.logger.error("Registration delivery #{delivery.id} rejected by SMTP, check provider diagnostics")
      delivery.update!(available_at: delivery.expires_at)
    rescue StandardError => error
      # SMTP errors may include mail contents or the recipient.
      Rails.logger.warn("Registration delivery #{delivery.id} failed (#{error.class.name})")
      Registration::Readiness.suspend
      delivery.update!(available_at: Time.current + RETRY_DELAY)
    else
      delivery.update!(delivered_at: Time.current)
    end
  end
end
