class ApplicationController < ActionController::API
  before_action :authenticate_request!

  rescue_from JwtService::ExpiredTokenError,  with: :render_unauthorized
  rescue_from JwtService::InvalidTokenError,  with: :render_unauthorized
  rescue_from ActiveRecord::RecordNotFound,   with: :render_not_found
  rescue_from ActionController::ParameterMissing, with: :render_unprocessable

  private

  def append_info_to_payload(payload)
    super
    payload[:tenant_id] = Current.tenant&.id
    payload[:user_id]   = Current.user_id
    payload[:is_admin]  = Current.is_admin
  end

  def authenticate_request!
    token = request.headers["Authorization"]&.split(" ")&.last
    return render_unauthorized unless token

    payload = JwtService.verify(token)
    session_id = payload["session_id"]

    session_record = Rails.cache.fetch("aiva_session:#{session_id}", expires_in: 5.minutes) do
      AivaSession.find_by(id: session_id)
    end
    return render_unauthorized unless session_record
    return render_unauthorized if session_record.expired?

    Current.session  = session_record
    Current.tenant   = session_record.lms_tenant
    Current.user_id  = payload["user_id"]
    Current.is_admin = payload["is_admin"]
  rescue JwtService::ExpiredTokenError, JwtService::InvalidTokenError
    render_unauthorized
  end

  def require_admin!
    render_forbidden unless Current.is_admin
  end

  def render_unauthorized(exception = nil)
    render json: { error: { code: "UNAUTHORIZED", message: "Token is invalid or has expired." } }, status: :unauthorized
  end

  def render_forbidden(exception = nil)
    render json: { error: { code: "FORBIDDEN", message: "Forbidden." } }, status: :forbidden
  end

  def render_not_found(exception = nil)
    render json: { error: { code: "NOT_FOUND", message: exception&.message || "Resource not found." } }, status: :not_found
  end

  def render_unprocessable(exception = nil)
    render json: { error: { code: "UNPROCESSABLE", message: exception&.message || "Invalid parameters." } }, status: :unprocessable_entity
  end
end
