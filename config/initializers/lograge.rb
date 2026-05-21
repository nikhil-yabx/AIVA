Rails.application.configure do
  config.lograge.enabled = true
  config.lograge.formatter = Lograge::Formatters::Json.new
  config.lograge.base_controller_class = "ActionController::API"

  config.lograge.custom_options = lambda do |event|
    payload = event.payload
    {
      request_id: payload[:headers]&.[]("X-Request-Id"),
      tenant_id:  payload[:tenant_id],
      user_id:    payload[:user_id],
      is_admin:   payload[:is_admin]
    }.compact
  end
end
