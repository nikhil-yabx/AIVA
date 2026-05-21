Rack::Attack.throttle("auth/ip", limit: 10, period: 60) do |req|
  req.ip if req.path.start_with?("/api/v1/auth")
end

Rack::Attack.throttled_responder = lambda do |_env|
  [429, { "Content-Type" => "application/json" }, [{ error: { code: "TOO_MANY_REQUESTS", message: "Rate limit exceeded. Try again later." } }.to_json]]
end
