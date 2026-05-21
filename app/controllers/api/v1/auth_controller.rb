module Api
  module V1
    class AuthController < ApplicationController
      skip_before_action :authenticate_request!, only: :callback

      # POST /api/v1/auth/callback
      def callback
        lms_host = params.require(:lms_host)
        token    = params.require(:token)

        session = LmsAuthService.authenticate(lms_host: lms_host, token: token)
        jwt     = JwtService.issue(session)

        render json: auth_response(session, jwt), status: :ok
      rescue LmsAuthService::ForbiddenError
        render json: error_body("FORBIDDEN", "Access denied."), status: :forbidden
      rescue LmsAuthService::UnauthorizedError
        render json: error_body("UNAUTHORIZED", "Token is invalid or inactive."), status: :unauthorized
      rescue LmsAuthService::GatewayError
        render json: error_body("BAD_GATEWAY", "LMS is unreachable."), status: :bad_gateway
      end

      # POST /api/v1/auth/refresh
      def refresh
        # authenticate_request! already ran; Current.session is loaded
        session = Current.session
        jwt = JwtService.issue(session)
        render json: auth_response(session, jwt), status: :ok
      end

      private

      def auth_response(session, jwt)
        metadata = session.user_metadata || {}
        {
          token: jwt,
          expires_at: session.expires_at.iso8601,
          user: {
            id:       session.lms_user_id,
            name:     metadata["name"] || metadata["username"],
            email:    metadata["email"],
            is_admin: session.is_admin
          }
        }
      end

      def error_body(code, message)
        { error: { code: code, message: message } }
      end
    end
  end
end
