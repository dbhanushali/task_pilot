module Api::V1::JsonResponse
  HEADERS = {
    "cache-control" => "no-store",
    "referrer-policy" => "no-referrer",
    "x-content-type-options" => "nosniff",
    "content-security-policy" => "default-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'"
  }.freeze

  def self.error(code, message, fields: nil)
    { error: { code: code, message: message, fields: fields }.compact }
  end

  # Transport errors are returned before a Rails controller can render them.
  def self.rack_error(status, code, message)
    headers = HEADERS.merge("content-type" => "application/json; charset=utf-8")
    [ status, headers, [ JSON.generate(error(code, message)) ] ]
  end
end
