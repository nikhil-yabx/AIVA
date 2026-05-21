require "rails_helper"

RSpec.describe GroqExtractionService do
  def groq_response(text)
    {
      "choices" => [{ "message" => { "role" => "assistant", "content" => text } }],
      "model" => "llama-3.3-70b-versatile"
    }
  end

  def stub_groq_response(text)
    allow(GROQ_CLIENT).to receive(:chat).and_return(groq_response(text))
  end

  describe ".call" do
    context "when Groq returns a valid full JSON block" do
      let(:full_json) do
        <<~JSON.strip
          {"partner":{"name":"Acme","country":"KE","set_currency_manually":false,"enable_kyc":true,"excise_fee_type":"percent","excise_fee":0.1,"vat_fee_type":"percent","vat_fee":0.16,"display_name":"Acme","file_storage_service":"s3"},"disburse_wallet":{"name":"DW","mno_type":"mpesa","msisdn":"254700000000","pin":"1234"},"collection_wallet":{"name":"CW","mno_type":"mpesa","msisdn":"254711000000","pin":"5678"},"products":[{"product_type":"loan","name":"P1","product_variant":[{"name":"V1","min_loan_amount":100,"max_loan_amount":10000,"balance_round_off_type":"round","loan_duration":30,"duration_unit":"days"}]}],"funding_sources":[{"description":"Fund1","required_rate_of_return":0.15,"product_name":"P1"}]}
        JSON
      end
      let(:assistant_text) { "Here is the data:\n\n```json\n#{full_json}\n```" }

      before { stub_groq_response(assistant_text) }

      it "returns the raw JSON string" do
        result = described_class.call(text: "doc text")
        expect(result[:raw_json]).to eq(full_json)
      end

      it "returns the parsed hash" do
        result = described_class.call(text: "doc text")
        expect(result[:parsed]).to include("partner", "disburse_wallet", "collection_wallet", "products", "funding_sources")
      end

      it "returns a valid validation result" do
        result = described_class.call(text: "doc text")
        expect(result[:validation][:valid]).to be(true)
        expect(result[:validation][:missing_fields]).to eq([])
        expect(result[:validation][:errors]).to eq([])
      end
    end

    context "when Groq returns no JSON block" do
      before { stub_groq_response("I could not find structured partner data in the provided document.") }

      it "returns nil raw_json and nil parsed" do
        result = described_class.call(text: "doc text")
        expect(result[:raw_json]).to be_nil
        expect(result[:parsed]).to be_nil
      end

      it "returns an invalid validation result" do
        result = described_class.call(text: "doc text")
        expect(result[:validation][:valid]).to be(false)
        expect(result[:validation][:errors]).to include(/No JSON block/)
      end
    end

    context "when Groq returns a JSON block that fails to parse" do
      before do
        stub_groq_response("Here:\n```json\n{ not: valid }\n```")
      end

      it "returns raw_json but nil parsed" do
        result = described_class.call(text: "doc text")
        expect(result[:raw_json]).to include("not")
        expect(result[:parsed]).to be_nil
      end

      it "returns an invalid validation result with a parse error message" do
        result = described_class.call(text: "doc text")
        expect(result[:validation][:valid]).to be(false)
        expect(result[:validation][:errors]).to include(/Could not parse/)
      end
    end

    context "when Groq returns a partial JSON block" do
      let(:partial_json) { '{"partner":{"name":"Acme"}}' }

      before { stub_groq_response("```json\n#{partial_json}\n```") }

      it "parses what is present and reports missing fields" do
        result = described_class.call(text: "doc text")
        expect(result[:parsed]).to eq({ "partner" => { "name" => "Acme" } })
        expect(result[:validation][:valid]).to be(false)
        expect(result[:validation][:missing_fields]).to include(
          "disburse_wallet", "collection_wallet", "products", "funding_sources"
        )
      end
    end
  end
end
