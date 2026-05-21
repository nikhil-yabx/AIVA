require "rails_helper"

RSpec.describe LmsSubmissionService do
  let(:tenant) do
    create(
      :lms_tenant,
      host: "orange.lms.com",
      ingestion_endpoint: "/api/v1/admin/setup/ingest"
    )
  end
  let(:conversation) do
    create(:conversation, lms_tenant: tenant, built_json: { "partner" => { "name" => "Acme" } })
  end
  let(:session) { create(:aiva_session, lms_tenant: tenant, lms_token: "lms-bearer-token") }
  let(:ingestion_url) { "https://orange.lms.com/api/v1/admin/setup/ingest" }

  describe ".call" do
    context "with a 2xx response" do
      before do
        stub_request(:post, ingestion_url)
          .to_return(
            status: 201,
            body: { id: "tenant-abc", status: "created" }.to_json,
            headers: { "Content-Type" => "application/json" }
          )
      end

      it "returns success: true and the 2xx status" do
        result = described_class.call(conversation: conversation, session: session)
        expect(result[:success]).to be(true)
        expect(result[:status]).to eq(201)
      end

      it "returns the parsed body" do
        result = described_class.call(conversation: conversation, session: session)
        expect(result[:body]).to include("id" => "tenant-abc", "status" => "created")
      end

      it "sends the conversation built_json in the request body" do
        described_class.call(conversation: conversation, session: session)
        expect(WebMock).to have_requested(:post, ingestion_url)
          .with(body: hash_including("partner" => { "name" => "Acme" }))
      end

      it "sends the lms_token as a Bearer authorization" do
        described_class.call(conversation: conversation, session: session)
        expect(WebMock).to have_requested(:post, ingestion_url)
          .with(headers: { "Authorization" => "Bearer lms-bearer-token" })
      end
    end

    context "with a 4xx response" do
      before do
        stub_request(:post, ingestion_url)
          .to_return(
            status: 422,
            body: { errors: ["bad data"] }.to_json,
            headers: { "Content-Type" => "application/json" }
          )
      end

      it "returns success: false and the failure status" do
        result = described_class.call(conversation: conversation, session: session)
        expect(result[:success]).to be(false)
        expect(result[:status]).to eq(422)
        expect(result[:body]).to include("errors" => ["bad data"])
      end
    end

    context "with a 5xx response" do
      before do
        stub_request(:post, ingestion_url).to_return(status: 502, body: "Bad Gateway")
      end

      it "returns success: false and the 5xx status" do
        result = described_class.call(conversation: conversation, session: session)
        expect(result[:success]).to be(false)
        expect(result[:status]).to eq(502)
      end
    end

    context "when the connection fails" do
      before do
        stub_request(:post, ingestion_url).to_raise(Faraday::ConnectionFailed.new("boom"))
      end

      it "raises GatewayError" do
        expect {
          described_class.call(conversation: conversation, session: session)
        }.to raise_error(LmsSubmissionService::GatewayError, /unreachable/)
      end
    end

    context "when the request times out" do
      before do
        stub_request(:post, ingestion_url).to_raise(Faraday::TimeoutError.new("timeout"))
      end

      it "raises GatewayError" do
        expect {
          described_class.call(conversation: conversation, session: session)
        }.to raise_error(LmsSubmissionService::GatewayError, /unreachable/)
      end
    end
  end
end
