require "rails_helper"

RSpec.describe Conversation, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:lms_tenant) }
    it { is_expected.to have_many(:messages).dependent(:destroy) }
    it { is_expected.to have_many(:uploaded_files).dependent(:destroy) }
  end

  describe "validations" do
    subject { build(:conversation) }

    it { is_expected.to validate_presence_of(:lms_user_id) }
    it { is_expected.to validate_inclusion_of(:mode).in_array(Conversation::MODES) }
    it { is_expected.to validate_inclusion_of(:status).in_array(Conversation::STATUSES) }
  end

  describe "constants" do
    it "defines the available modes" do
      expect(Conversation::MODES).to eq(%w[chat upload])
    end

    it "defines the available statuses" do
      expect(Conversation::STATUSES).to eq(%w[in_progress completed submitted failed])
    end
  end

  describe "before_create :set_expires_at" do
    it "sets expires_at when tenant has retention_conversations_days" do
      tenant = create(:lms_tenant, retention_conversations_days: 30)
      Timecop.freeze(Time.current) do
        conversation = create(:conversation, lms_tenant: tenant)
        expect(conversation.expires_at).to be_within(1.second).of(30.days.from_now)
      end
    end

    it "leaves expires_at nil when tenant has no retention setting" do
      tenant = create(:lms_tenant, retention_conversations_days: nil)
      conversation = create(:conversation, lms_tenant: tenant)
      expect(conversation.expires_at).to be_nil
    end
  end

  describe "factory traits" do
    it ":upload_mode produces an upload conversation" do
      conversation = build(:conversation, :upload_mode)
      expect(conversation.mode).to eq("upload")
    end

    it ":submitted produces a submitted conversation" do
      conversation = build(:conversation, :submitted)
      expect(conversation.status).to eq("submitted")
    end
  end
end
