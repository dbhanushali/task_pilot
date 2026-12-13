require "digest"
require "securerandom"

Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self
    policy.script_src :self
    policy.style_src :self

    # Rails' built-in /up page uses these two inline status colors.
    health_styles = %w[green red].map { |color| "'sha256-#{Digest::SHA256.base64digest("background-color: #{color}")}'" }
    policy.style_src_attr :unsafe_hashes, *health_styles

    policy.img_src :self, :data, :blob
    policy.object_src :none
    policy.base_uri :self
    policy.frame_ancestors :none
    policy.form_action :self
  end

  config.content_security_policy_nonce_generator = ->(_request) { SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[script-src]
  config.content_security_policy_report_only = ENV["TASK_PILOT_CSP_REPORT_ONLY"] == "1"
end
