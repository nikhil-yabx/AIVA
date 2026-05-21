require "rails_helper"

RSpec.describe JwtService do
  let(:session) { create(:aiva_session) }

  describe ".issue" do
    it "returns a JWT string with three dot-separated parts" do
      token = described_class.issue(session)
      expect(token).to be_a(String)
      expect(token.split(".").size).to eq(3)
    end

    it "encodes session_id, tenant_id, user_id, is_admin, and exp claims" do
      token = described_class.issue(session)
      payload = described_class.verify(token)

      expect(payload[:session_id]).to eq(session.id)
      expect(payload[:tenant_id]).to eq(session.lms_tenant_id)
      expect(payload[:user_id]).to eq(session.lms_user_id)
      expect(payload[:is_admin]).to eq(session.is_admin)
      expect(payload[:exp]).to eq(session.expires_at.to_i)
    end
  end

  describe ".verify" do
    it "returns a HashWithIndifferentAccess of the payload" do
      token = described_class.issue(session)
      payload = described_class.verify(token)
      expect(payload).to be_a(HashWithIndifferentAccess)
      expect(payload["session_id"]).to eq(session.id)
      expect(payload[:session_id]).to eq(session.id)
    end

    it "raises ExpiredTokenError for an expired token" do
      expired_session = create(:aiva_session, :expired)
      token = described_class.issue(expired_session)
      expect { described_class.verify(token) }.to raise_error(JwtService::ExpiredTokenError)
    end

    it "raises InvalidTokenError for a tampered token" do
      token = described_class.issue(session)
      tampered = token + "garbage"
      expect { described_class.verify(tampered) }.to raise_error(JwtService::InvalidTokenError)
    end

    it "raises InvalidTokenError for a malformed token" do
      expect { described_class.verify("not.a.valid.jwt") }.to raise_error(JwtService::InvalidTokenError)
    end

    it "raises InvalidTokenError for a token signed with a different secret" do
      payload = { session_id: session.id, exp: 1.hour.from_now.to_i }
      foreign_token = JWT.encode(payload, "different_secret_key_value_here_12345", "HS256")
      expect { described_class.verify(foreign_token) }.to raise_error(JwtService::InvalidTokenError)
    end
  end
end
