require "rails_helper"

RSpec.describe LmsAuthService do
  let!(:tenant) do
    create(
      :lms_tenant,
      host: "orange.lms.com",
      oauth_client_id: "aiva_client",
      oauth_client_secret: "super_secret",
      introspect_path: "/oauth/introspect"
    )
  end
  let(:token) { "lms-issued-token" }
  let(:introspect_url) { "https://orange.lms.com/oauth/introspect" }

  describe ".authenticate" do
    context "when host is not found" do
      it "raises ForbiddenError" do
        expect {
          described_class.authenticate(lms_host: "unknown.lms.com", token: token)
        }.to raise_error(LmsAuthService::ForbiddenError, /Unknown host/)
      end
    end

    context "when introspect returns active=true" do
      let(:user_id) { "user-123" }
      let(:body) do
        {
          active: true,
          sub: user_id,
          scope: "read write",
          email: "alice@example.com"
        }.to_json
      end

      before do
        stub_request(:post, introspect_url)
          .to_return(status: 200, body: body, headers: { "Content-Type" => "application/json" })
      end

      it "creates an AivaSession" do
        expect {
          described_class.authenticate(lms_host: tenant.host, token: token)
        }.to change(AivaSession, :count).by(1)
      end

      it "returns an AivaSession with the introspected user data" do
        session = described_class.authenticate(lms_host: tenant.host, token: token)
        expect(session.lms_user_id).to eq(user_id)
        expect(session.lms_tenant_id).to eq(tenant.id)
        expect(session.lms_token).to eq(token)
        expect(session.is_admin).to be(false)
      end

      it "stores user_metadata from the introspect body" do
        session = described_class.authenticate(lms_host: tenant.host, token: token)
        expect(session.user_metadata["email"]).to eq("alice@example.com")
      end

      it "sets expires_at in the future" do
        session = described_class.authenticate(lms_host: tenant.host, token: token)
        expect(session.expires_at).to be > Time.current
      end

      it "reuses an existing session for the same user" do
        described_class.authenticate(lms_host: tenant.host, token: token)
        expect {
          described_class.authenticate(lms_host: tenant.host, token: token)
        }.not_to change(AivaSession, :count)
      end
    end

    context "when scopes include an admin scope" do
      before do
        body = { active: true, sub: "admin-user", scope: "read aiva_admin" }.to_json
        stub_request(:post, introspect_url)
          .to_return(status: 200, body: body, headers: { "Content-Type" => "application/json" })
      end

      it "marks the session as admin" do
        session = described_class.authenticate(lms_host: tenant.host, token: token)
        expect(session.is_admin).to be(true)
      end
    end

    context "when introspect returns active=false" do
      before do
        stub_request(:post, introspect_url)
          .to_return(status: 200, body: { active: false }.to_json,
                     headers: { "Content-Type" => "application/json" })
      end

      it "raises UnauthorizedError" do
        expect {
          described_class.authenticate(lms_host: tenant.host, token: token)
        }.to raise_error(LmsAuthService::UnauthorizedError, /inactive/)
      end
    end

    context "when introspect returns active=true but no subject" do
      before do
        stub_request(:post, introspect_url)
          .to_return(status: 200, body: { active: true }.to_json,
                     headers: { "Content-Type" => "application/json" })
      end

      it "raises UnauthorizedError" do
        expect {
          described_class.authenticate(lms_host: tenant.host, token: token)
        }.to raise_error(LmsAuthService::UnauthorizedError, /No user identifier/)
      end
    end

    context "when introspect returns 4xx" do
      before do
        stub_request(:post, introspect_url).to_return(status: 401, body: "")
      end

      it "raises UnauthorizedError" do
        expect {
          described_class.authenticate(lms_host: tenant.host, token: token)
        }.to raise_error(LmsAuthService::UnauthorizedError)
      end
    end

    context "when introspect returns 5xx" do
      before do
        stub_request(:post, introspect_url).to_return(status: 500, body: "")
      end

      it "raises GatewayError" do
        expect {
          described_class.authenticate(lms_host: tenant.host, token: token)
        }.to raise_error(LmsAuthService::GatewayError)
      end
    end

    context "when the network connection fails" do
      before do
        stub_request(:post, introspect_url).to_raise(Faraday::ConnectionFailed.new("boom"))
      end

      it "raises GatewayError" do
        expect {
          described_class.authenticate(lms_host: tenant.host, token: token)
        }.to raise_error(LmsAuthService::GatewayError, /unreachable/)
      end
    end
  end
end
