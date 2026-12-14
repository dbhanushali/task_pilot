require "rails_helper"
require "rswag/specs"

RSpec.configure do |config|
  config.openapi_root = Rails.root.join(ENV["CHECK_OPENAPI"] == "1" ? "tmp/swagger" : "swagger").to_s
  config.openapi_format = :json

  name = { type: :string, minLength: 1, maxLength: 100 }
  email_limit = TaskPilot::Identity::EmailAddress::MAX_LENGTH
  email = { type: :string, example: "alex@example.test",
    pattern: "^ *(?=[!-~]{1,#{email_limit}} *$)[!-?A-~]+@[!-?A-~]+ *$",
    description: "One ASCII email address, at most #{email_limit} bytes after removing outer ASCII spaces. " \
      "Controls and the registration-retired.invalid domain are rejected. " \
      "Identity matching ignores case and preserves dots and plus tags." }
  password = { type: :string, format: :password, writeOnly: true, minLength: Registration::Input::MIN_PASSWORD_LENGTH,
    maxLength: Registration::Input::MAX_PASSWORD_LENGTH,
    description: "15–128 Unicode code points (up to 512 UTF-8 bytes). Spaces are significant. NUL is forbidden." }
  consent = { type: :boolean, enum: [ true ] }
  token = { type: :string, writeOnly: true, pattern: "^[0-9a-f]{48}\\.[0-9a-f]{64}$",
    description: "Copy the matching single-use code from the email. Never put a code in a query string." }
  text = { type: :string }
  document = { version: text, text: text }
  object = lambda do |**properties|
    { type: :object, additionalProperties: false, properties: properties, required: properties.keys.map(&:to_s) }
  end
  linked_document = object.call(**document, url: text)

  config.openapi_specs = {
    "v1/openapi.json" => {
      openapi: "3.0.3",
      info: {
        title: "Task Pilot API", version: "v1",
        description: "Anonymous registration. Use synthetic data only. Try it out sends real requests to this server. " \
          "Read both policies before signup. POSTs require uncompressed JSON objects of at most 16 KiB. " \
          "Query parameters are rejected. Public limits apply to policy reads and writes. No operation signs you in."
      },
      paths: {},
      components: {
        schemas: {
          Signup: object.call(name: name, organization_name: name, email: email,
            password: password.merge(description: "#{password[:description]} Common or repeated passwords return 422 with password error too_common."),
            password_confirmation: password.merge(description: "Must match the password exactly."),
            terms_accepted: consent, privacy_acknowledged: consent),
          Resend: object.call(email: email),
          Confirmation: object.call(token: token, password: password),
          Cancellation: object.call(token: token),
          Policies: object.call(terms: linked_document, privacy: linked_document),
          Policy: object.call(**document, kind: { type: :string, enum: %w[terms privacy] }),
          Accepted: object.call(status: { type: :string, enum: [ "accepted" ] }, message: text),
          Instructions: object.call(status: { type: :string, enum: [ "instructions" ] }, message: text),
          Verified: object.call(status: { type: :string, enum: [ "verified" ] }),
          Error: object.call(error: {
            type: :object, required: %w[code message], additionalProperties: false,
            description: "Signup and resend return 503 with code delivery_unavailable while verification mail is unavailable. Retry later.",
            properties: { code: text, message: text, fields: { type: :object, additionalProperties: text } }
          })
        }
      }
    }
  }
end
