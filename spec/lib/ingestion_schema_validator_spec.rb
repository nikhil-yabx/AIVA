require "rails_helper"

RSpec.describe IngestionSchemaValidator do
  let(:valid_json) do
    {
      "partner" => {
        "name" => "Acme",
        "country" => "KE",
        "set_currency_manually" => false,
        "enable_kyc" => true,
        "excise_fee_type" => "percent",
        "excise_fee" => 0.1,
        "vat_fee_type" => "percent",
        "vat_fee" => 0.16,
        "display_name" => "Acme",
        "file_storage_service" => "s3"
      },
      "disburse_wallet" => {
        "name" => "DW", "mno_type" => "mpesa", "msisdn" => "254700000000", "pin" => "1234"
      },
      "collection_wallet" => {
        "name" => "CW", "mno_type" => "mpesa", "msisdn" => "254711000000", "pin" => "5678"
      },
      "products" => [
        {
          "product_type" => "loan",
          "name" => "P1",
          "product_variant" => [
            {
              "name" => "V1",
              "min_loan_amount" => 100,
              "max_loan_amount" => 10_000,
              "balance_round_off_type" => "round",
              "loan_duration" => 30,
              "duration_unit" => "days"
            }
          ]
        }
      ],
      "funding_sources" => [
        { "description" => "Fund1", "required_rate_of_return" => 0.15, "product_name" => "P1" }
      ]
    }
  end

  describe ".validate" do
    context "with a fully valid JSON" do
      it "returns valid: true with no missing fields or errors" do
        result = described_class.validate(valid_json)
        expect(result[:valid]).to be(true)
        expect(result[:missing_fields]).to eq([])
        expect(result[:errors]).to eq([])
      end
    end

    context "with missing top-level keys" do
      it "reports each missing top-level field" do
        result = described_class.validate({})
        expect(result[:valid]).to be(false)
        expect(result[:missing_fields]).to include(
          "partner", "disburse_wallet", "collection_wallet", "products", "funding_sources"
        )
      end
    end

    context "when partner is missing required fields" do
      it "reports each missing partner field with dot notation" do
        json = valid_json.dup
        json["partner"] = { "name" => "Acme" }
        result = described_class.validate(json)
        expect(result[:valid]).to be(false)
        expect(result[:missing_fields]).to include(
          "partner.country", "partner.set_currency_manually",
          "partner.enable_kyc", "partner.excise_fee_type",
          "partner.vat_fee_type", "partner.display_name",
          "partner.file_storage_service"
        )
      end
    end

    context "when partner is not a hash" do
      it "reports an error" do
        json = valid_json.dup
        json["partner"] = "oops"
        result = described_class.validate(json)
        expect(result[:errors]).to include("partner must be a hash")
      end
    end

    context "when a wallet is missing fields" do
      it "reports each missing wallet field" do
        json = valid_json.dup
        json["disburse_wallet"] = { "name" => "DW" }
        result = described_class.validate(json)
        expect(result[:missing_fields]).to include(
          "disburse_wallet.mno_type",
          "disburse_wallet.msisdn",
          "disburse_wallet.pin"
        )
      end
    end

    context "when a wallet is not a hash" do
      it "reports an error" do
        json = valid_json.dup
        json["collection_wallet"] = []
        result = described_class.validate(json)
        expect(result[:errors]).to include("collection_wallet must be a hash")
      end
    end

    context "when products is empty" do
      it "reports a non-empty array error" do
        json = valid_json.dup
        json["products"] = []
        result = described_class.validate(json)
        expect(result[:errors]).to include("products must be a non-empty array")
      end
    end

    context "when a product is missing fields" do
      it "reports the missing product fields with array index" do
        json = valid_json.dup
        json["products"] = [{ "name" => "P1" }]
        result = described_class.validate(json)
        expect(result[:missing_fields]).to include(
          "products[0].product_type",
          "products[0].product_variant"
        )
      end
    end

    context "when product_variant is empty" do
      it "reports a non-empty array error" do
        json = valid_json.dup
        json["products"] = [{ "product_type" => "loan", "name" => "P1", "product_variant" => [] }]
        result = described_class.validate(json)
        expect(result[:errors]).to include("products[0].product_variant must be a non-empty array")
      end
    end

    context "when a product variant is missing fields" do
      it "reports each missing variant field" do
        json = valid_json.dup
        json["products"] = [
          {
            "product_type" => "loan",
            "name" => "P1",
            "product_variant" => [{ "name" => "V1" }]
          }
        ]
        result = described_class.validate(json)
        expect(result[:missing_fields]).to include(
          "products[0].product_variant[0].min_loan_amount",
          "products[0].product_variant[0].max_loan_amount",
          "products[0].product_variant[0].balance_round_off_type",
          "products[0].product_variant[0].loan_duration",
          "products[0].product_variant[0].duration_unit"
        )
      end
    end

    context "when funding_sources is empty" do
      it "reports a non-empty array error" do
        json = valid_json.dup
        json["funding_sources"] = []
        result = described_class.validate(json)
        expect(result[:errors]).to include("funding_sources must be a non-empty array")
      end
    end

    context "when a funding source is missing fields" do
      it "reports each missing field with array index" do
        json = valid_json.dup
        json["funding_sources"] = [{ "description" => "Fund1" }]
        result = described_class.validate(json)
        expect(result[:missing_fields]).to include(
          "funding_sources[0].required_rate_of_return",
          "funding_sources[0].product_name"
        )
      end
    end

    context "with a non-hash input" do
      it "treats it as empty and reports all top-level fields missing" do
        result = described_class.validate("not a hash")
        expect(result[:valid]).to be(false)
        expect(result[:missing_fields]).to include(
          "partner", "disburse_wallet", "collection_wallet", "products", "funding_sources"
        )
      end
    end
  end
end
