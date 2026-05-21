class JwtService
  ALGORITHM = "HS256"

  class << self
    def issue(session)
      payload = {
        session_id: session.id,
        tenant_id:  session.lms_tenant_id,
        user_id:    session.lms_user_id,
        is_admin:   session.is_admin,
        exp:        session.expires_at.to_i
      }
      JWT.encode(payload, secret, ALGORITHM)
    end

    def verify(token)
      decoded = JWT.decode(token, secret, true, { algorithm: ALGORITHM })
      decoded.first.with_indifferent_access
    rescue JWT::ExpiredSignature => e
      raise ExpiredTokenError, e.message
    rescue JWT::DecodeError => e
      raise InvalidTokenError, e.message
    end

    private

    def secret
      ENV.fetch("JWT_SECRET") { Rails.application.secret_key_base }
    end
  end

  class ExpiredTokenError < StandardError; end
  class InvalidTokenError < StandardError; end
end
