require "rails_helper"

RSpec.describe LmsTenant, type: :model do
  describe "associations" do
    it { is_expected.to have_many(:conversations).dependent(:destroy) }
    it { is_expected.to have_many(:aiva_sessions).dependent(:destroy) }
  end

  describe "validations" do
    subject { build(:lms_tenant) }

    it { is_expected.to validate_presence_of(:host) }
    it { is_expected.to validate_uniqueness_of(:host) }
    it { is_expected.to validate_presence_of(:display_name) }
    it { is_expected.to validate_presence_of(:introspect_path) }
    it { is_expected.to validate_presence_of(:ingestion_endpoint) }

    it "accepts a valid host format" do
      tenant = build(:lms_tenant, host: "orange.lms.com")
      expect(tenant).to be_valid
    end

    it "rejects an invalid host format" do
      tenant = build(:lms_tenant, host: "not a host")
      expect(tenant).not_to be_valid
      expect(tenant.errors[:host]).to be_present
    end

    it "rejects hosts without a TLD" do
      tenant = build(:lms_tenant, host: "localhost")
      expect(tenant).not_to be_valid
    end

    it "allows nil retention_conversations_days" do
      tenant = build(:lms_tenant, retention_conversations_days: nil)
      expect(tenant).to be_valid
    end

    it "rejects zero retention_conversations_days" do
      tenant = build(:lms_tenant, retention_conversations_days: 0)
      expect(tenant).not_to be_valid
    end

    it "rejects negative retention_uploads_days" do
      tenant = build(:lms_tenant, retention_uploads_days: -1)
      expect(tenant).not_to be_valid
    end

    it "rejects non-integer retention_sessions_days" do
      tenant = build(:lms_tenant, retention_sessions_days: 1.5)
      expect(tenant).not_to be_valid
    end

    it "accepts a positive integer retention_sessions_days" do
      tenant = build(:lms_tenant, retention_sessions_days: 7)
      expect(tenant).to be_valid
    end
  end

  describe "#introspect_url" do
    it "joins host and introspect_path with https scheme" do
      tenant = build(:lms_tenant, host: "orange.lms.com", introspect_path: "/oauth/introspect")
      expect(tenant.introspect_url).to eq("https://orange.lms.com/oauth/introspect")
    end
  end

  describe "#ingestion_url" do
    it "joins host and ingestion_endpoint with https scheme" do
      tenant = build(:lms_tenant, host: "orange.lms.com", ingestion_endpoint: "/api/v1/admin/setup/ingest")
      expect(tenant.ingestion_url).to eq("https://orange.lms.com/api/v1/admin/setup/ingest")
    end
  end

  describe "oauth_client_secret encryption" do
    it "stores the secret encrypted" do
      tenant = create(:lms_tenant, oauth_client_secret: "super_secret_value")
      expect(tenant.oauth_client_secret).to eq("super_secret_value")
      expect(tenant.encrypted_oauth_client_secret).not_to eq("super_secret_value")
      expect(tenant.encrypted_oauth_client_secret).to be_present
    end

    it "decrypts the secret on reload" do
      tenant = create(:lms_tenant, oauth_client_secret: "another_secret")
      reloaded = LmsTenant.find(tenant.id)
      expect(reloaded.oauth_client_secret).to eq("another_secret")
    end
  end
end
