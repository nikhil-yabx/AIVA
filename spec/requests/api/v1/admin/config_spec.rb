require "rails_helper"

RSpec.describe "Api::V1::Admin::Config", type: :request do
  let(:tenant) do
    create(:lms_tenant,
      retention_conversations_days: 30,
      retention_uploads_days: 14)
  end
  let(:admin_session) { create(:aiva_session, :admin, lms_tenant: tenant) }
  let(:admin_headers) { auth_headers(admin_session) }

  let(:regular_session) { create(:aiva_session, lms_tenant: tenant) }
  let(:regular_headers) { auth_headers(regular_session) }

  describe "GET /api/v1/admin/config" do
    it "returns 401 without auth" do
      get "/api/v1/admin/config"
      expect(response).to have_http_status(:unauthorized)
    end

    it "returns 403 for non-admins" do
      get "/api/v1/admin/config", headers: regular_headers
      expect(response).to have_http_status(:forbidden)
      expect(json_body.dig("error", "code")).to eq("FORBIDDEN")
    end

    it "returns the current tenant's retention config for admins" do
      get "/api/v1/admin/config", headers: admin_headers

      expect(response).to have_http_status(:ok)
      expect(json_body["config"]).to include(
        "retention_conversations_days" => 30,
        "retention_uploads_days"       => 14,
        "ingestion_endpoint"           => tenant.ingestion_endpoint,
        "introspect_path"              => tenant.introspect_path
      )
    end
  end

  describe "PATCH /api/v1/admin/config" do
    it "returns 401 without auth" do
      patch "/api/v1/admin/config",
        params: { config: { retention_conversations_days: 90 } }.to_json,
        headers: { "Content-Type" => "application/json" }

      expect(response).to have_http_status(:unauthorized)
    end

    it "returns 403 for non-admins" do
      patch "/api/v1/admin/config",
        params: { config: { retention_conversations_days: 90 } }.to_json,
        headers: regular_headers

      expect(response).to have_http_status(:forbidden)
    end

    it "updates the retention config for admins" do
      patch "/api/v1/admin/config",
        params: { config: {
          retention_conversations_days: 90,
          retention_uploads_days:       60
        } }.to_json,
        headers: admin_headers

      expect(response).to have_http_status(:ok)
      expect(json_body["config"]).to include(
        "retention_conversations_days" => 90,
        "retention_uploads_days"       => 60
      )

      tenant.reload
      expect(tenant.retention_conversations_days).to eq(90)
      expect(tenant.retention_uploads_days).to eq(60)
    end

    it "updates ingestion_endpoint and introspect_path" do
      patch "/api/v1/admin/config",
        params: { config: {
          ingestion_endpoint: "/api/v2/admin/setup/ingest",
          introspect_path:    "/oauth2/introspect"
        } }.to_json,
        headers: admin_headers

      expect(response).to have_http_status(:ok)
      expect(json_body["config"]["ingestion_endpoint"]).to eq("/api/v2/admin/setup/ingest")
      expect(json_body["config"]["introspect_path"]).to eq("/oauth2/introspect")
    end

    it "returns 422 on invalid retention values" do
      patch "/api/v1/admin/config",
        params: { config: { retention_conversations_days: -5 } }.to_json,
        headers: admin_headers

      expect(response).to have_http_status(:unprocessable_entity)
      expect(json_body.dig("error", "code")).to eq("UNPROCESSABLE")
      expect(json_body.dig("error", "details")).to be_an(Array)
    end

    it "returns 422 when the config key is missing" do
      patch "/api/v1/admin/config",
        params: {}.to_json,
        headers: admin_headers

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end
end
