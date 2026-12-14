RSpec.describe "Registration deployment" do
  it "passes public settings through Kamal and keeps SMTP credentials in secrets" do
    public_settings = {
      "TASK_PILOT_REGISTRATION_ORIGIN" => "https://accounts.example.test",
      "TASK_PILOT_REGISTRATION_FROM" => "registration@example.test",
      "TASK_PILOT_SMTP_ADDRESS" => "smtp.example.test",
      "TASK_PILOT_SMTP_PORT" => "587"
    }
    variables = public_settings.merge(
      "TASK_PILOT_HOST" => "accounts.example.test", "TASK_PILOT_IMAGE" => "team/example",
      "TASK_PILOT_DEPLOY_HOST" => "host.example.test", "TASK_PILOT_TLS_TERMINATION" => "kamal",
      "KAMAL_REGISTRY_SERVER" => "registry.example.test", "KAMAL_REGISTRY_USERNAME" => "test",
      "RAILS_MASTER_KEY" => "synthetic"
    )
    template = Rails.root.join("config/deploy.yml").read
    stub_const("ENV", variables)
    rendered = ERB.new(template).result
    env = YAML.safe_load(rendered).fetch("env")
    expect(env.fetch("clear")).to include(public_settings)
    %w[TASK_PILOT_SMTP_USERNAME TASK_PILOT_SMTP_PASSWORD].each do |key|
      expect(env.fetch("secret")).to include(key)
      expect(env.fetch("clear")).not_to have_key(key)
      expect(Rails.root.join(".kamal/secrets").read.lines.map(&:chomp)).to include("#{key}=$#{key}")
    end
  end
end
