require "rails_helper"

RSpec.describe UploadedFile, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:conversation) }
  end

  describe "validations" do
    subject { build(:uploaded_file) }

    it { is_expected.to validate_presence_of(:original_filename) }
    it { is_expected.to validate_presence_of(:content_type) }
    it { is_expected.to validate_presence_of(:storage_path) }
    it { is_expected.to validate_presence_of(:file_size) }
    it { is_expected.to validate_numericality_of(:file_size).is_greater_than(0) }

    it "accepts allowed content types" do
      FileContentExtractor::SUPPORTED_TYPES.each do |type|
        upload = build(:uploaded_file, content_type: type)
        expect(upload).to be_valid, "expected #{type} to be valid"
      end
    end

    it "rejects unsupported content types" do
      upload = build(:uploaded_file, content_type: "image/png")
      expect(upload).not_to be_valid
      expect(upload.errors[:content_type]).to include("is not an allowed file type")
    end
  end

  describe "before_create :set_expires_at" do
    it "sets expires_at when tenant has retention_uploads_days" do
      tenant = create(:lms_tenant, retention_uploads_days: 7)
      conversation = create(:conversation, lms_tenant: tenant)
      Timecop.freeze(Time.current) do
        upload = create(:uploaded_file, conversation: conversation)
        expect(upload.expires_at).to be_within(1.second).of(7.days.from_now)
      end
    end

    it "leaves expires_at nil when tenant has no retention setting" do
      tenant = create(:lms_tenant, retention_uploads_days: nil)
      conversation = create(:conversation, lms_tenant: tenant)
      upload = create(:uploaded_file, conversation: conversation)
      expect(upload.expires_at).to be_nil
    end
  end
end
