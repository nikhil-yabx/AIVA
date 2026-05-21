require "base64"
require "json"

class LmsAuthService
  class ForbiddenError < StandardError; end
  class UnauthorizedError < StandardError; end
  class GatewayError < StandardError; end

  def self.authenticate(lms_host:, token:)
    new(lms_host: lms_host, token: token).authenticate
  end

  def initialize(lms_host:, token:)
    @lms_host = lms_host
    @token = token
  end

  def authenticate
    tenant = find_tenant
    response = introspect(tenant)
    payload = parse_response(response)
    upsert_session(tenant, payload)
  end

  private

  def find_tenant
    LmsTenant.find_by(host: @lms_host) or raise ForbiddenError, "Unknown host"
  end

  def introspect(tenant)
    conn = Faraday.new do |f|
      f.options.open_timeout = 2
      f.options.timeout = 5
      f.request :retry, max: 1, retry_statuses: [],
                exceptions: [Faraday::ConnectionFailed, Faraday::TimeoutError]
      f.request :url_encoded
      f.response :raise_error
    end

    conn.post(tenant.introspect_url) do |req|
      req.headers["Authorization"] = "Basic #{Base64.strict_encode64("#{tenant.oauth_client_id}:#{tenant.oauth_client_secret}")}"
      req.body = { token: @token }
    end
  rescue Faraday::ConnectionFailed, Faraday::TimeoutError => e
    raise GatewayError, "LMS unreachable: #{e.message}"
  rescue Faraday::ClientError => e
    raise UnauthorizedError, "LMS rejected token: #{e.response_status}"
  rescue Faraday::ServerError => e
    raise GatewayError, "LMS error: #{e.response_status}"
  end

  def parse_response(response)
    body = JSON.parse(response.body)
    raise UnauthorizedError, "Token is inactive" unless body["active"] == true

    user_id = body["sub"] || body["user_id"]
    raise UnauthorizedError, "No user identifier in introspect response" unless user_id

    scopes = body["scope"].is_a?(String) ? body["scope"].split : Array(body["scope"])
    {
      user_id: user_id,
      scopes: scopes,
      user_metadata: body
    }
  end

  def upsert_session(tenant, payload)
    admin_scopes = ENV.fetch("AIVA_ADMIN_SCOPE_NAMES", "admin,aiva_admin").split(",").map(&:strip)
    is_admin = (payload[:scopes] & admin_scopes).any?

    expiry = parse_jwt_expiry
    session = AivaSession.find_or_initialize_by(
      lms_tenant_id: tenant.id,
      lms_user_id: payload[:user_id]
    )
    session.lms_token = @token
    session.user_metadata = payload[:user_metadata]
    session.is_admin = is_admin
    session.expires_at = Time.current + expiry
    session.save!
    session
  end

  def parse_jwt_expiry
    raw = ENV.fetch("JWT_EXPIRY", "8h")
    case raw
    when /\A(\d+)h\z/ then $1.to_i.hours
    when /\A(\d+)m\z/ then $1.to_i.minutes
    when /\A(\d+)d\z/ then $1.to_i.days
    else 8.hours
    end
  end
end
