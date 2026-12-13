class RegistrationDeliveryJob < ApplicationJob
  BATCH_SIZE = 25
  LEASE = 5.minutes
  RETRY_DELAY = 1.minute

  def perform
    RegistrationDelivery.ready(Time.current).order(:available_at, :id).limit(BATCH_SIZE).pluck(:id).each do |id|
      dispatch(id)
    end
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

    delivered = send_message(delivery)
    if delivered
      delivery.update!(delivered_at: Time.current)
    else
      delivery.update!(available_at: Time.current + RETRY_DELAY)
    end
  end

  def send_message(delivery)
    RegistrationMailer.deliver_record!(delivery)
    true
  rescue StandardError => error
    # SMTP errors may include mail contents or the recipient.
    Rails.logger.warn("Registration delivery #{delivery.id} failed (#{error.class.name})")
    false
  end
end
