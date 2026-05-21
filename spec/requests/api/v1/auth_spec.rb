require "rails_helper"

RSpec.describe "Api::V1::Auth", type: :request do
  let(:tenant) { create(:lms_tenant) }
  let(:session) { create(:aiva_session, lms_tenant: tenant) }

  describe "POST /api/v1/auth/callback" do
    let(:payload) { { lms_host: tenant.host, token: "lms-token-xyz" }.to_json }
    let(:headers) { { "Content-Type" => "application/json" } }

    context "with a valid LMS token" do
      before do
        allow(LmsAuthService).to receive(:authenticate).and_return(session)
      end

      it "returns a JWT and user info" do
        post "/api/v1/auth/callback", params: payload, headers: headers

        expect(response).to have_http_status(:ok)
        expect(json_body).to include("token", "expires_at", "user")
        expect(json_body["token"]).to be_a(String).and(be_present)
        expect(json_body["user"]).to include(
          "id"       => session.lms_user_id,
          "is_admin" => session.is_admin
        )
      end

      it "calls LmsAuthService.authenticate with parsed host and token" do
        post "/api/v1/auth/callback", params: payload, headers: headers

        expect(LmsAuthService).to have_received(:authenticate)
          .with(lms_host: tenant.host, token: "lms-token-xyz")
      end

      it "returns expires_at as an ISO-8601 string" do
        post "/api/v1/auth/callback", params: payload, headers: headers

        expect { Time.iso8601(json_body["expires_at"]) }.not_to raise_error
      end
    end

    context "when required params are missing" do
      it "returns 422 when lms_host is missing" do
        post "/api/v1/auth/callback",
          params: { token: "abc" }.to_json,
          headers: headers

        expect(response).to have_http_status(:unprocessable_entity)
      end

      it "returns 422 when token is missing" do
        post "/api/v1/auth/callback",
          params: { lms_host: tenant.host }.to_json,
          headers: headers

        expect(response).to have_http_status(:unprocessable_entity)
      end
    end

    context "when LmsAuthService raises ForbiddenError" do
      before do
        allow(LmsAuthService).to receive(:authenticate)
          .and_raise(LmsAuthService::ForbiddenError)
      end

      it "returns 403 with a FORBIDDEN error code" do
        post "/api/v1/auth/callback", params: payload, headers: headers

        expect(response).to have_http_status(:forbidden)
        expect(json_body.dig("error", "code")).to eq("FORBIDDEN")
      end
    end

    context "when LmsAuthService raises UnauthorizedError" do
      before do
        allow(LmsAuthService).to receive(:authenticate)
          .and_raise(LmsAuthService::UnauthorizedError)
      end

      it "returns 401 with an UNAUTHORIZED error code" do
        post "/api/v1/auth/callback", params: payload, headers: headers

        expect(response).to have_http_status(:unauthorized)
        expect(json_body.dig("error", "code")).to eq("UNAUTHORIZED")
      end
    end

    context "when LmsAuthService raises GatewayError" do
      before do
        allow(LmsAuthService).to receive(:authenticate)
          .and_raise(LmsAuthService::GatewayError)
      end

      it "returns 502 with a BAD_GATEWAY error code" do
        post "/api/v1/auth/callback", params: payload, headers: headers

        expect(response).to have_http_status(:bad_gateway)
        expect(json_body.dig("error", "code")).to eq("BAD_GATEWAY")
      end
    end
  end

  describe "POST /api/v1/auth/refresh" do
    context "with a valid Authorization header" do
      let(:headers) { auth_headers(session) }

      it "returns a fresh JWT for the session" do
        post "/api/v1/auth/refresh", headers: headers

        expect(response).to have_http_status(:ok)
        expect(json_body).to include("token", "expires_at", "user")
        expect(json_body["user"]["id"]).to eq(session.lms_user_id)
      end
    end

    context "without an Authorization header" do
      it "returns 401" do
        post "/api/v1/auth/refresh"

        expect(response).to have_http_status(:unauthorized)
        expect(json_body.dig("error", "code")).to eq("UNAUTHORIZED")
      end
    end

    context "with an invalid token" do
      it "returns 401" do
        post "/api/v1/auth/refresh",
          headers: { "Authorization" => "Bearer not-a-jwt" }

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context "with an expired session" do
      let(:expired_session) { create(:aiva_session, :expired, lms_tenant: tenant) }

      it "returns 401" do
        # Issue a token while expiry is in the past — JWT lib will reject.
        token = JwtService.issue(expired_session)
        post "/api/v1/auth/refresh",
          headers: { "Authorization" => "Bearer #{token}" }

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end
end
