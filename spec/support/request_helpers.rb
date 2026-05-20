module RequestHelpers
  def auth_headers(session)
    token = JwtService.issue(session)
    { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" }
  end

  def json_body
    JSON.parse(response.body)
  end
end
