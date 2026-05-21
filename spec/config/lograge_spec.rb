require "rails_helper"

RSpec.describe "Lograge configuration" do
  let(:lograge_config) { Rails.application.config.lograge }

  it "is enabled" do
    expect(lograge_config.enabled).to be true
  end

  it "uses JSON formatter for single-line JSON log lines" do
    expect(lograge_config.formatter).to be_a(Lograge::Formatters::Json)
  end

  it "uses ActionController::API as base controller class" do
    expect(lograge_config.base_controller_class).to eq("ActionController::API")
  end

  it "produces a single-line JSON log line via the formatter" do
    line = lograge_config.formatter.call(method: "GET", path: "/x", status: 200, duration: 1.0)
    expect(line).not_to include("\n")
    expect { JSON.parse(line) }.not_to raise_error
  end

  describe "custom_options lambda" do
    let(:custom_options) { lograge_config.custom_options }

    it "extracts request_id, tenant_id, user_id, is_admin from the payload" do
      event = double("event", payload: {
        headers:   { "X-Request-Id" => "req-123" },
        tenant_id: 7,
        user_id:   "user-9",
        is_admin:  true
      })

      result = custom_options.call(event)

      expect(result).to eq(
        request_id: "req-123",
        tenant_id: 7,
        user_id:   "user-9",
        is_admin:  true
      )
    end

    it "omits keys with nil values via compact" do
      event = double("event", payload: { headers: nil, tenant_id: nil, user_id: nil, is_admin: nil })

      expect(custom_options.call(event)).to eq({})
    end

    it "does not include JWT tokens, secrets, or raw params from the payload" do
      event = double("event", payload: {
        headers:    { "X-Request-Id" => "req-1", "Authorization" => "Bearer SECRET_JWT" },
        tenant_id:  1,
        user_id:    "u1",
        is_admin:   false,
        params:     { lms_token: "SHOULD_NOT_LEAK", oauth_client_secret: "NOPE" }
      })

      result = custom_options.call(event)

      expect(result.keys).to contain_exactly(:request_id, :tenant_id, :user_id, :is_admin)
      expect(result.to_json).not_to include("SECRET_JWT")
      expect(result.to_json).not_to include("SHOULD_NOT_LEAK")
      expect(result.to_json).not_to include("NOPE")
    end
  end
end
