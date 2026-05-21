require "rails_helper"

RSpec.describe "Api::V1::Messages", type: :request do
  let(:tenant) { create(:lms_tenant) }
  let(:session) { create(:aiva_session, lms_tenant: tenant) }
  let(:headers) { auth_headers(session) }
  let(:conversation) do
    create(:conversation, lms_tenant: tenant, lms_user_id: session.lms_user_id)
  end

  before do
    allow(ClaudeChatService).to receive(:call).and_return(
      content:    "Hello from Claude",
      built_json: { "partner" => { "name" => "Acme" } }
    )
  end

  describe "POST /api/v1/conversations/:conversation_id/messages" do
    context "without authentication" do
      it "returns 401" do
        post "/api/v1/conversations/#{conversation.id}/messages",
          params: { content: "Hi" }.to_json,
          headers: { "Content-Type" => "application/json" }

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context "with a chat conversation in progress" do
      it "returns the assistant response" do
        post "/api/v1/conversations/#{conversation.id}/messages",
          params: { content: "Hello there" }.to_json,
          headers: headers

        expect(response).to have_http_status(:ok)
        expect(json_body["message"]).to include(
          "role"       => "assistant",
          "content"    => "Hello from Claude",
          "built_json" => { "partner" => { "name" => "Acme" } }
        )
      end

      it "calls ClaudeChatService.call with the conversation and trimmed content" do
        post "/api/v1/conversations/#{conversation.id}/messages",
          params: { content: "  Padded message  " }.to_json,
          headers: headers

        expect(ClaudeChatService).to have_received(:call)
          .with(conversation: an_instance_of(Conversation), user_message: "Padded message")
      end
    end

    context "for an upload-mode conversation" do
      let(:upload_conversation) do
        create(:conversation, :upload_mode,
          lms_tenant: tenant,
          lms_user_id: session.lms_user_id)
      end

      it "returns 422" do
        post "/api/v1/conversations/#{upload_conversation.id}/messages",
          params: { content: "Hi" }.to_json,
          headers: headers

        expect(response).to have_http_status(:unprocessable_entity)
        expect(json_body.dig("error", "code")).to eq("UNPROCESSABLE")
      end
    end

    context "for a non-in_progress conversation" do
      let(:submitted_conversation) do
        create(:conversation, :submitted,
          lms_tenant: tenant,
          lms_user_id: session.lms_user_id)
      end

      it "returns 422" do
        post "/api/v1/conversations/#{submitted_conversation.id}/messages",
          params: { content: "Hi" }.to_json,
          headers: headers

        expect(response).to have_http_status(:unprocessable_entity)
      end
    end

    context "with blank content" do
      it "returns 422 for empty content" do
        post "/api/v1/conversations/#{conversation.id}/messages",
          params: { content: "" }.to_json,
          headers: headers

        expect(response).to have_http_status(:unprocessable_entity)
        expect(json_body.dig("error", "message")).to match(/content/i)
      end

      it "returns 422 for whitespace-only content" do
        post "/api/v1/conversations/#{conversation.id}/messages",
          params: { content: "   " }.to_json,
          headers: headers

        expect(response).to have_http_status(:unprocessable_entity)
      end

      it "returns 422 when content is missing" do
        post "/api/v1/conversations/#{conversation.id}/messages",
          params: {}.to_json,
          headers: headers

        expect(response).to have_http_status(:unprocessable_entity)
      end
    end

    context "for a conversation in another tenant" do
      let(:other_tenant) { create(:lms_tenant) }
      let(:other_conversation) do
        create(:conversation,
          lms_tenant: other_tenant,
          lms_user_id: session.lms_user_id)
      end

      it "returns 404" do
        post "/api/v1/conversations/#{other_conversation.id}/messages",
          params: { content: "Hi" }.to_json,
          headers: headers

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "POST /api/v1/conversations/:conversation_id/messages/create_stream" do
    context "with a valid request" do
      it "responds with text/event-stream content type" do
        post "/api/v1/conversations/#{conversation.id}/messages/create_stream",
          params: { content: "Hello" }.to_json,
          headers: headers

        expect(response).to have_http_status(:ok)
        expect(response.content_type).to start_with("text/event-stream")
      end

      it "writes a data frame and a [DONE] sentinel to the stream" do
        post "/api/v1/conversations/#{conversation.id}/messages/create_stream",
          params: { content: "Hello" }.to_json,
          headers: headers

        expect(response.body).to include("data:")
        expect(response.body).to include("[DONE]")
      end
    end

    context "without authentication" do
      it "returns 401" do
        post "/api/v1/conversations/#{conversation.id}/messages/create_stream",
          params: { content: "Hi" }.to_json,
          headers: { "Content-Type" => "application/json" }

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context "for an upload-mode conversation" do
      let(:upload_conversation) do
        create(:conversation, :upload_mode,
          lms_tenant: tenant,
          lms_user_id: session.lms_user_id)
      end

      it "returns 422" do
        post "/api/v1/conversations/#{upload_conversation.id}/messages/create_stream",
          params: { content: "Hi" }.to_json,
          headers: headers

        expect(response).to have_http_status(:unprocessable_entity)
      end
    end

    context "with blank content" do
      it "returns 422" do
        post "/api/v1/conversations/#{conversation.id}/messages/create_stream",
          params: { content: "" }.to_json,
          headers: headers

        expect(response).to have_http_status(:unprocessable_entity)
      end
    end
  end
end
