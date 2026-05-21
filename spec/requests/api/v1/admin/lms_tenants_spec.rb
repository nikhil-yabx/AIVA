require "rails_helper"

RSpec.describe "Api::V1::Admin::LmsTenants", type: :request do
  let(:tenant) { create(:lms_tenant) }
  let(:admin_session) { create(:aiva_session, :admin, lms_tenant: tenant) }
  let(:admin_headers) { auth_headers(admin_session) }

  let(:regular_session) { create(:aiva_session, lms_tenant: tenant) }
  let(:regular_headers) { auth_headers(regular_session) }

  describe "GET /api/v1/admin/lms_tenants" do
    before { create_list(:lms_tenant, 2) }

    it "returns 401 without auth" do
      get "/api/v1/admin/lms_tenants"
      expect(response).to have_http_status(:unauthorized)
    end

    it "returns 403 for non-admins" do
      get "/api/v1/admin/lms_tenants", headers: regular_headers
      expect(response).to have_http_status(:forbidden)
      expect(json_body.dig("error", "code")).to eq("FORBIDDEN")
    end

    it "returns the list for admins" do
      get "/api/v1/admin/lms_tenants", headers: admin_headers

      expect(response).to have_http_status(:ok)
      expect(json_body).to have_key("lms_tenants")
      expect(json_body["lms_tenants"]).to be_an(Array)
      expect(json_body["lms_tenants"]).not_to be_empty

      summary = json_body["lms_tenants"].first
      expect(summary).to include("id", "host", "display_name", "created_at")
      expect(summary).not_to have_key("encrypted_oauth_client_secret")
      expect(summary).not_to have_key("oauth_client_secret")
    end
  end

  describe "GET /api/v1/admin/lms_tenants/:id" do
    it "returns 401 without auth" do
      get "/api/v1/admin/lms_tenants/#{tenant.id}"
      expect(response).to have_http_status(:unauthorized)
    end

    it "returns 403 for non-admins" do
      get "/api/v1/admin/lms_tenants/#{tenant.id}", headers: regular_headers
      expect(response).to have_http_status(:forbidden)
    end

    it "returns the full tenant for admins (without secret)" do
      get "/api/v1/admin/lms_tenants/#{tenant.id}", headers: admin_headers

      expect(response).to have_http_status(:ok)
      expect(json_body["lms_tenant"]).to include(
        "id"              => tenant.id,
        "host"            => tenant.host,
        "display_name"    => tenant.display_name,
        "oauth_client_id" => tenant.oauth_client_id
      )
      expect(json_body["lms_tenant"]).not_to have_key("encrypted_oauth_client_secret")
      expect(json_body["lms_tenant"]).not_to have_key("oauth_client_secret")
    end

    it "returns 404 for an unknown id" do
      get "/api/v1/admin/lms_tenants/999999", headers: admin_headers
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST /api/v1/admin/lms_tenants" do
    let(:valid_params) do
      {
        lms_tenant: {
          host:                "newschool.lms.com",
          display_name:        "New School",
          oauth_client_id:     "aiva_client",
          oauth_client_secret: "supersecret",
          introspect_path:     "/oauth/introspect",
          ingestion_endpoint:  "/api/v1/admin/setup/ingest"
        }
      }
    end

    it "returns 401 without auth" do
      post "/api/v1/admin/lms_tenants",
        params: valid_params.to_json,
        headers: { "Content-Type" => "application/json" }

      expect(response).to have_http_status(:unauthorized)
    end

    it "returns 403 for non-admins" do
      post "/api/v1/admin/lms_tenants",
        params: valid_params.to_json,
        headers: regular_headers

      expect(response).to have_http_status(:forbidden)
    end

    it "creates a tenant for admins and returns 201" do
      admin_headers # memoize so tenant/session exist before the count starts
      expect {
        post "/api/v1/admin/lms_tenants",
          params: valid_params.to_json,
          headers: admin_headers
      }.to change(LmsTenant, :count).by(1)

      expect(response).to have_http_status(:created)
      expect(json_body["lms_tenant"]).to include(
        "host"         => "newschool.lms.com",
        "display_name" => "New School"
      )
      expect(json_body["lms_tenant"]).not_to have_key("encrypted_oauth_client_secret")
    end

    it "returns 422 on invalid params" do
      post "/api/v1/admin/lms_tenants",
        params: { lms_tenant: { host: "" } }.to_json,
        headers: admin_headers

      expect(response).to have_http_status(:unprocessable_entity)
      expect(json_body.dig("error", "code")).to eq("UNPROCESSABLE")
      expect(json_body.dig("error", "details")).to be_an(Array)
    end
  end

  describe "PATCH /api/v1/admin/lms_tenants/:id" do
    it "returns 403 for non-admins" do
      patch "/api/v1/admin/lms_tenants/#{tenant.id}",
        params: { lms_tenant: { display_name: "Renamed" } }.to_json,
        headers: regular_headers

      expect(response).to have_http_status(:forbidden)
    end

    it "updates the tenant for admins" do
      patch "/api/v1/admin/lms_tenants/#{tenant.id}",
        params: { lms_tenant: { display_name: "Renamed Org" } }.to_json,
        headers: admin_headers

      expect(response).to have_http_status(:ok)
      expect(json_body["lms_tenant"]["display_name"]).to eq("Renamed Org")
      expect(tenant.reload.display_name).to eq("Renamed Org")
    end

    it "returns 422 on invalid updates" do
      patch "/api/v1/admin/lms_tenants/#{tenant.id}",
        params: { lms_tenant: { host: "" } }.to_json,
        headers: admin_headers

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it "returns 404 for an unknown id" do
      patch "/api/v1/admin/lms_tenants/999999",
        params: { lms_tenant: { display_name: "X" } }.to_json,
        headers: admin_headers

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "DELETE /api/v1/admin/lms_tenants/:id" do
    let!(:target) { create(:lms_tenant) }

    it "returns 403 for non-admins" do
      delete "/api/v1/admin/lms_tenants/#{target.id}", headers: regular_headers
      expect(response).to have_http_status(:forbidden)
    end

    it "deletes the tenant for admins and returns 204" do
      admin_headers # memoize so tenant/session exist before the count starts
      expect {
        delete "/api/v1/admin/lms_tenants/#{target.id}", headers: admin_headers
      }.to change(LmsTenant, :count).by(-1)

      expect(response).to have_http_status(:no_content)
      expect(response.body).to be_blank
    end

    it "returns 404 for an unknown id" do
      delete "/api/v1/admin/lms_tenants/999999", headers: admin_headers
      expect(response).to have_http_status(:not_found)
    end
  end
end
