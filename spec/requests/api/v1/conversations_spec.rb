require "rails_helper"

RSpec.describe "Api::V1::Conversations", type: :request do
  let(:tenant) { create(:lms_tenant) }
  let(:session) { create(:aiva_session, lms_tenant: tenant) }
  let(:headers) { auth_headers(session) }

  describe "POST /api/v1/conversations" do
    context "without authentication" do
      it "returns 401" do
        post "/api/v1/conversations",
          params: { mode: "chat" }.to_json,
          headers: { "Content-Type" => "application/json" }

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context "with valid params" do
      it "creates a chat conversation by default" do
        expect {
          post "/api/v1/conversations", params: {}.to_json, headers: headers
        }.to change(Conversation, :count).by(1)

        expect(response).to have_http_status(:created)
        expect(json_body["conversation"]).to include(
          "mode"   => "chat",
          "status" => "in_progress"
        )
        expect(json_body["conversation"]["id"]).to be_present
        expect(json_body["conversation"]["created_at"]).to be_present
      end

      it "creates an upload-mode conversation when requested" do
        post "/api/v1/conversations",
          params: { mode: "upload" }.to_json,
          headers: headers

        expect(response).to have_http_status(:created)
        expect(json_body["conversation"]["mode"]).to eq("upload")
      end

      it "scopes the conversation to the current tenant and user" do
        post "/api/v1/conversations",
          params: { mode: "chat" }.to_json,
          headers: headers

        created = Conversation.find(json_body["conversation"]["id"])
        expect(created.lms_tenant_id).to eq(tenant.id)
        expect(created.lms_user_id).to eq(session.lms_user_id)
      end
    end

    context "with invalid params" do
      it "returns 422 for an invalid mode" do
        post "/api/v1/conversations",
          params: { mode: "bogus" }.to_json,
          headers: headers

        expect(response).to have_http_status(:unprocessable_entity)
        expect(json_body.dig("error", "code")).to eq("UNPROCESSABLE")
      end
    end
  end

  describe "GET /api/v1/conversations/:id" do
    let(:conversation) do
      create(:conversation, lms_tenant: tenant, lms_user_id: session.lms_user_id)
    end

    context "without authentication" do
      it "returns 401" do
        get "/api/v1/conversations/#{conversation.id}"
        expect(response).to have_http_status(:unauthorized)
      end
    end

    context "with the owning user" do
      it "returns the conversation with messages" do
        create(:message, conversation: conversation, role: "user", content: "Hello")
        create(:message, :assistant, conversation: conversation, content: "Hi!")

        get "/api/v1/conversations/#{conversation.id}", headers: headers

        expect(response).to have_http_status(:ok)
        expect(json_body["conversation"]).to include(
          "id"     => conversation.id,
          "mode"   => "chat",
          "status" => "in_progress"
        )
        expect(json_body["conversation"]["messages"].length).to eq(2)
        expect(json_body["conversation"]["messages"].map { |m| m["role"] })
          .to eq(%w[user assistant])
      end
    end

    context "with another tenant's conversation" do
      let(:other_tenant) { create(:lms_tenant) }
      let(:other_conversation) do
        create(:conversation,
          lms_tenant: other_tenant,
          lms_user_id: session.lms_user_id)
      end

      it "returns 404" do
        get "/api/v1/conversations/#{other_conversation.id}", headers: headers

        expect(response).to have_http_status(:not_found)
        expect(json_body.dig("error", "code")).to eq("NOT_FOUND")
      end
    end

    context "with another user's conversation (non-admin)" do
      let(:other_conversation) do
        create(:conversation, lms_tenant: tenant, lms_user_id: "someone-else")
      end

      it "returns 404" do
        get "/api/v1/conversations/#{other_conversation.id}", headers: headers

        expect(response).to have_http_status(:not_found)
      end
    end

    context "as an admin" do
      let(:admin_session) { create(:aiva_session, :admin, lms_tenant: tenant) }
      let(:admin_headers) { auth_headers(admin_session) }
      let(:other_user_conversation) do
        create(:conversation, lms_tenant: tenant, lms_user_id: "another-user")
      end

      it "can fetch a conversation belonging to a different user in the same tenant" do
        get "/api/v1/conversations/#{other_user_conversation.id}",
          headers: admin_headers

        expect(response).to have_http_status(:ok)
        expect(json_body["conversation"]["id"]).to eq(other_user_conversation.id)
      end
    end

    context "for a non-existent id" do
      it "returns 404" do
        get "/api/v1/conversations/999999", headers: headers
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "GET /api/v1/conversations/:id/json_preview" do
    let(:conversation) do
      create(:conversation,
        lms_tenant: tenant,
        lms_user_id: session.lms_user_id,
        built_json: { "partner" => { "name" => "Acme" } })
    end

    it "returns the conversation's built_json" do
      get "/api/v1/conversations/#{conversation.id}/json_preview", headers: headers

      expect(response).to have_http_status(:ok)
      expect(json_body).to eq("json" => { "partner" => { "name" => "Acme" } })
    end

    it "returns 401 without auth" do
      get "/api/v1/conversations/#{conversation.id}/json_preview"
      expect(response).to have_http_status(:unauthorized)
    end

    it "returns 404 for another tenant's conversation" do
      other_tenant = create(:lms_tenant)
      other_conversation = create(:conversation,
        lms_tenant: other_tenant,
        lms_user_id: session.lms_user_id)

      get "/api/v1/conversations/#{other_conversation.id}/json_preview",
        headers: headers

      expect(response).to have_http_status(:not_found)
    end
  end
end
