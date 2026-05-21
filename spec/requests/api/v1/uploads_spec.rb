require "rails_helper"
require "tempfile"

RSpec.describe "Api::V1::Uploads", type: :request do
  let(:tenant) { create(:lms_tenant) }
  let(:session) { create(:aiva_session, lms_tenant: tenant) }
  let(:token) { JwtService.issue(session) }
  let(:upload_headers) { { "Authorization" => "Bearer #{token}" } }

  let(:conversation) do
    create(:conversation, :upload_mode,
      lms_tenant: tenant,
      lms_user_id: session.lms_user_id)
  end

  def build_uploaded_file(content_type: "application/pdf",
                         filename: "test.pdf",
                         contents: "fake pdf content")
    file = Tempfile.new([ "upload", File.extname(filename) ])
    file.binmode
    file.write(contents)
    file.rewind
    Rack::Test::UploadedFile.new(file.path, content_type, original_filename: filename)
  end

  before do
    allow(FileContentExtractor).to receive(:extract)
      .and_return("Extracted text from document")
    allow(ClaudeExtractionService).to receive(:call).and_return(
      raw_json:   nil,
      parsed:     { "partner" => { "name" => "Acme" } },
      validation: { valid: true, missing_fields: [], errors: [] }
    )
    allow(FileUtils).to receive(:mkdir_p)
    allow(FileUtils).to receive(:cp)
  end

  describe "POST /api/v1/uploads" do
    context "without authentication" do
      it "returns 401" do
        post "/api/v1/uploads",
          params: { file: build_uploaded_file, conversation_id: conversation.id }

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context "with a valid PDF and an upload-mode conversation" do
      it "creates an uploaded_file and marks the conversation completed" do
        expect {
          post "/api/v1/uploads",
            params: { file: build_uploaded_file, conversation_id: conversation.id },
            headers: upload_headers
        }.to change(UploadedFile, :count).by(1)

        expect(response).to have_http_status(:created)
        expect(json_body["upload"]).to include(
          "original_filename" => "test.pdf",
          "processed"         => true
        )
        expect(json_body["upload"]["validation"]).to include("valid" => true)

        conversation.reload
        expect(conversation.status).to eq("completed")
        expect(conversation.built_json).to eq("partner" => { "name" => "Acme" })
      end

      it "stubs filesystem writes so no real I/O happens" do
        post "/api/v1/uploads",
          params: { file: build_uploaded_file, conversation_id: conversation.id },
          headers: upload_headers

        expect(FileUtils).to have_received(:mkdir_p)
        expect(FileUtils).to have_received(:cp)
      end
    end

    context "when no file is provided" do
      it "returns 422" do
        post "/api/v1/uploads",
          params: { conversation_id: conversation.id },
          headers: upload_headers

        expect(response).to have_http_status(:unprocessable_entity)
        expect(json_body.dig("error", "message")).to match(/file is required/i)
      end
    end

    context "when the file exceeds the max size" do
      before { ENV["MAX_UPLOAD_SIZE_MB"] = "0" }
      after  { ENV.delete("MAX_UPLOAD_SIZE_MB") }

      it "returns 422" do
        post "/api/v1/uploads",
          params: { file: build_uploaded_file, conversation_id: conversation.id },
          headers: upload_headers

        expect(response).to have_http_status(:unprocessable_entity)
        expect(json_body.dig("error", "message")).to match(/maximum allowed size/i)
      end
    end

    context "when the file type is unsupported" do
      it "returns 422" do
        bad = build_uploaded_file(
          content_type: "image/png",
          filename: "test.png",
          contents: "binary"
        )

        post "/api/v1/uploads",
          params: { file: bad, conversation_id: conversation.id },
          headers: upload_headers

        expect(response).to have_http_status(:unprocessable_entity)
        expect(json_body.dig("error", "message")).to match(/unsupported/i)
      end
    end

    context "when the conversation is not in upload mode" do
      let(:chat_conversation) do
        create(:conversation,
          lms_tenant: tenant,
          lms_user_id: session.lms_user_id)
      end

      it "returns 422" do
        post "/api/v1/uploads",
          params: { file: build_uploaded_file, conversation_id: chat_conversation.id },
          headers: upload_headers

        expect(response).to have_http_status(:unprocessable_entity)
        expect(json_body.dig("error", "message")).to match(/upload mode/i)
      end
    end

    context "when FileContentExtractor raises UnsupportedFileTypeError" do
      before do
        allow(FileContentExtractor).to receive(:extract)
          .and_raise(FileContentExtractor::UnsupportedFileTypeError)
      end

      it "returns 422" do
        post "/api/v1/uploads",
          params: { file: build_uploaded_file, conversation_id: conversation.id },
          headers: upload_headers

        expect(response).to have_http_status(:unprocessable_entity)
      end
    end

    context "when the conversation belongs to another tenant" do
      let(:other_tenant) { create(:lms_tenant) }
      let(:other_conversation) do
        create(:conversation, :upload_mode,
          lms_tenant: other_tenant,
          lms_user_id: session.lms_user_id)
      end

      it "returns 404" do
        post "/api/v1/uploads",
          params: { file: build_uploaded_file, conversation_id: other_conversation.id },
          headers: upload_headers

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "GET /api/v1/uploads/:id" do
    let(:headers) { auth_headers(session) }
    let(:uploaded_file) { create(:uploaded_file, conversation: conversation) }

    it "returns the upload details" do
      get "/api/v1/uploads/#{uploaded_file.id}", headers: headers

      expect(response).to have_http_status(:ok)
      expect(json_body["upload"]).to include(
        "id"                => uploaded_file.id,
        "original_filename" => uploaded_file.original_filename,
        "content_type"      => uploaded_file.content_type,
        "file_size"         => uploaded_file.file_size,
        "conversation_id"   => conversation.id
      )
    end

    it "returns 401 without auth" do
      get "/api/v1/uploads/#{uploaded_file.id}"
      expect(response).to have_http_status(:unauthorized)
    end

    it "returns 404 for an upload in another tenant" do
      other_tenant = create(:lms_tenant)
      other_conversation = create(:conversation, :upload_mode,
        lms_tenant: other_tenant,
        lms_user_id: session.lms_user_id)
      other_upload = create(:uploaded_file, conversation: other_conversation)

      get "/api/v1/uploads/#{other_upload.id}", headers: headers

      expect(response).to have_http_status(:not_found)
    end

    it "returns 404 for an upload owned by another user (non-admin)" do
      other_user_conversation = create(:conversation, :upload_mode,
        lms_tenant: tenant,
        lms_user_id: "someone-else")
      other_upload = create(:uploaded_file, conversation: other_user_conversation)

      get "/api/v1/uploads/#{other_upload.id}", headers: headers

      expect(response).to have_http_status(:not_found)
    end
  end
end
