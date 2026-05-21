require "rails_helper"

RSpec.describe "Api::V1::Submissions", type: :request do
  let(:tenant) { create(:lms_tenant) }
  let(:session) { create(:aiva_session, lms_tenant: tenant) }
  let(:headers) { auth_headers(session) }

  let(:completed_conversation) do
    create(:conversation,
      lms_tenant: tenant,
      lms_user_id: session.lms_user_id,
      status: "completed",
      built_json: { "partner" => { "name" => "Acme" } })
  end

  describe "POST /api/v1/submissions" do
    context "without authentication" do
      it "returns 401" do
        post "/api/v1/submissions",
          params: { conversation_id: completed_conversation.id }.to_json,
          headers: { "Content-Type" => "application/json" }

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context "when conversation_id is missing" do
      it "returns 422" do
        post "/api/v1/submissions",
          params: {}.to_json,
          headers: headers

        expect(response).to have_http_status(:unprocessable_entity)
        expect(json_body.dig("error", "message")).to match(/conversation_id/)
      end
    end

    context "with a completed conversation and a successful LMS push" do
      before do
        allow(LmsSubmissionService).to receive(:call).and_return(
          success: true, status: 200, body: { "ok" => true }
        )
      end

      it "submits and returns 200 with the LMS response" do
        post "/api/v1/submissions",
          params: { conversation_id: completed_conversation.id }.to_json,
          headers: headers

        expect(response).to have_http_status(:ok)
        expect(json_body["submission"]).to include(
          "conversation_id" => completed_conversation.id,
          "status"          => "submitted",
          "lms_response"    => { "ok" => true }
        )

        expect(completed_conversation.reload.status).to eq("submitted")
      end
    end

    context "when the conversation is already submitted" do
      let(:submitted_conversation) do
        create(:conversation, :submitted,
          lms_tenant: tenant,
          lms_user_id: session.lms_user_id,
          built_json: { "partner" => { "name" => "Acme" } })
      end

      it "is idempotent and returns 200 without calling LmsSubmissionService" do
        allow(LmsSubmissionService).to receive(:call)

        post "/api/v1/submissions",
          params: { conversation_id: submitted_conversation.id }.to_json,
          headers: headers

        expect(response).to have_http_status(:ok)
        expect(json_body["submission"]).to include(
          "conversation_id" => submitted_conversation.id,
          "status"          => "submitted"
        )
        expect(LmsSubmissionService).not_to have_received(:call)
      end
    end

    context "when the conversation is still in progress" do
      let(:in_progress) do
        create(:conversation,
          lms_tenant: tenant,
          lms_user_id: session.lms_user_id)
      end

      it "returns 422" do
        post "/api/v1/submissions",
          params: { conversation_id: in_progress.id }.to_json,
          headers: headers

        expect(response).to have_http_status(:unprocessable_entity)
        expect(json_body.dig("error", "message")).to match(/completed/i)
      end
    end

    context "when the conversation has no built_json" do
      let(:empty_conversation) do
        create(:conversation,
          lms_tenant: tenant,
          lms_user_id: session.lms_user_id,
          status: "completed",
          built_json: {})
      end

      it "returns 422" do
        post "/api/v1/submissions",
          params: { conversation_id: empty_conversation.id }.to_json,
          headers: headers

        expect(response).to have_http_status(:unprocessable_entity)
        expect(json_body.dig("error", "message")).to match(/no data/i)
      end
    end

    context "when the LMS rejects the submission" do
      before do
        allow(LmsSubmissionService).to receive(:call).and_return(
          success: false, status: 422, body: { "errors" => [ "bad data" ] }
        )
      end

      it "returns 422 with SUBMISSION_FAILED" do
        post "/api/v1/submissions",
          params: { conversation_id: completed_conversation.id }.to_json,
          headers: headers

        expect(response).to have_http_status(:unprocessable_entity)
        expect(json_body.dig("error", "code")).to eq("SUBMISSION_FAILED")
        expect(json_body.dig("error", "details")).to eq("errors" => [ "bad data" ])
        expect(completed_conversation.reload.status).to eq("completed")
      end
    end

    context "when LmsSubmissionService raises GatewayError" do
      before do
        allow(LmsSubmissionService).to receive(:call)
          .and_raise(LmsSubmissionService::GatewayError)
      end

      it "returns 502" do
        post "/api/v1/submissions",
          params: { conversation_id: completed_conversation.id }.to_json,
          headers: headers

        expect(response).to have_http_status(:bad_gateway)
        expect(json_body.dig("error", "code")).to eq("GATEWAY_ERROR")
      end
    end

    context "when the conversation belongs to another tenant" do
      let(:other_tenant) { create(:lms_tenant) }
      let(:other_conversation) do
        create(:conversation,
          lms_tenant: other_tenant,
          lms_user_id: session.lms_user_id,
          status: "completed",
          built_json: { "partner" => { "name" => "Acme" } })
      end

      it "returns 404" do
        post "/api/v1/submissions",
          params: { conversation_id: other_conversation.id }.to_json,
          headers: headers

        expect(response).to have_http_status(:not_found)
      end
    end
  end
end
