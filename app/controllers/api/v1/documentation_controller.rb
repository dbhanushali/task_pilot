class Api::V1::DocumentationController < ActionController::Base
  def index
    render layout: false
  end

  def openapi
    send_file Rails.root.join("swagger/v1/openapi.json"), type: "application/json", disposition: "inline"
  end
end
