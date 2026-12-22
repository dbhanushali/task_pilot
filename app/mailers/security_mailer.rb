class SecurityMailer < ApplicationMailer
  def password_changed(user)
    @user = user
    mail(to: user.email, subject: "Your Task Pilot password was changed") do |format|
      format.text { render plain: "Your Task Pilot password was changed. If this was not you, revoke your sessions and contact support." }
    end
  end

  def sessions_revoked(user, count:)
    @user = user
    @count = count
    mail(to: user.email, subject: "Task Pilot sessions were revoked") do |format|
      format.text { render plain: "#{count} Task Pilot session(s) were revoked." }
    end
  end

  def new_device_login(user, session_record)
    @user = user
    @session = session_record
    mail(to: user.email, subject: "New device signed in to Task Pilot") do |format|
      format.text { render plain: "A new device signed in to your Task Pilot account: #{session_record.device_name} from #{session_record.ip_address}." }
    end
  end

  def suspicious_login(user, session_record)
    @user = user
    @session = session_record
    mail(to: user.email, subject: "Suspicious Task Pilot sign-in detected") do |format|
      format.text { render plain: "A sign-in from a new device or location was detected: #{session_record.device_name} from #{session_record.ip_address}." }
    end
  end

  def account_deactivated(user)
    @user = user
    mail(to: user.email, subject: "Your Task Pilot account was deactivated") do |format|
      format.text { render plain: "Your Task Pilot account was deactivated." }
    end
  end

  def account_suspended(user)
    @user = user
    mail(to: user.email, subject: "Your Task Pilot account was suspended") do |format|
      format.text { render plain: "Your Task Pilot account was suspended." }
    end
  end
end
