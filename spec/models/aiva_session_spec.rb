require "rails_helper"

RSpec.describe AivaSession, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:lms_tenant) }
  end

  describe "validations" do
    subject { build(:aiva_session) }

    it { is_expected.to validate_presence_of(:lms_user_id) }
    it { is_expected.to validate_presence_of(:expires_at) }
  end

  describe "#expired?" do
    it "returns false when expires_at is in the future" do
      session = build(:aiva_session, expires_at: 1.hour.from_now)
      expect(session.expired?).to be(false)
    end

    it "returns true when expires_at is in the past" do
      session = build(:aiva_session, :expired)
      expect(session.expired?).to be(true)
    end
  end

  describe "lms_token encryption" do
    it "stores lms_token encrypted on disk" do
      session = create(:aiva_session, lms_token: "raw_token_value")
      expect(session.lms_token).to eq("raw_token_value")
      expect(session.encrypted_lms_token).not_to eq("raw_token_value")
      expect(session.encrypted_lms_token).to be_present
    end

    it "decrypts lms_token after reload" do
      session = create(:aiva_session, lms_token: "another_raw_token")
      reloaded = AivaSession.find(session.id)
      expect(reloaded.lms_token).to eq("another_raw_token")
    end
  end

  describe "factory traits" do
    it ":admin marks the session as admin" do
      session = build(:aiva_session, :admin)
      expect(session.is_admin).to be(true)
    end

    it ":expired creates a session with a past expires_at" do
      session = build(:aiva_session, :expired)
      expect(session.expired?).to be(true)
    end
  end
end
