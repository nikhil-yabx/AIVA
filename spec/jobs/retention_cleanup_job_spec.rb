require "rails_helper"

RSpec.describe RetentionCleanupJob, type: :job do
  let(:storage_root) { Rails.root.join("tmp/uploads").to_s }

  before do
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("UPLOAD_STORAGE_PATH", "storage").and_return(storage_root)
  end

  describe "#perform" do
    let!(:tenant) { create(:lms_tenant) }

    it "is enqueued on the cleanup queue" do
      expect(described_class.new.queue_name).to eq("cleanup")
    end

    context "expired AivaSession" do
      it "deletes sessions whose expires_at is in the past" do
        expired = create(:aiva_session, lms_tenant: tenant, expires_at: 1.hour.ago)
        active  = create(:aiva_session, lms_tenant: tenant, expires_at: 8.hours.from_now)

        described_class.new.perform

        expect(AivaSession.where(id: expired.id)).to be_empty
        expect(AivaSession.where(id: active.id)).to exist
      end
    end

    context "expired Conversation" do
      it "deletes conversations whose expires_at is in the past" do
        tenant.update!(retention_conversations_days: 1)
        Timecop.freeze(2.days.ago) do
          @old = create(:conversation, lms_tenant: tenant)
        end
        @new = create(:conversation, lms_tenant: tenant)

        described_class.new.perform

        expect(Conversation.where(id: @old.id)).to be_empty
        expect(Conversation.where(id: @new.id)).to exist
      end

      it "leaves conversations with nil expires_at alone" do
        keeper = create(:conversation, lms_tenant: tenant)
        expect(keeper.expires_at).to be_nil

        described_class.new.perform

        expect(Conversation.where(id: keeper.id)).to exist
      end
    end

    context "expired UploadedFile" do
      let(:storage_path) { File.join(storage_root, "to-delete.pdf") }
      let(:foreign_path) { "/etc/passwd-shadow-not-really" }

      before do
        FileUtils.mkdir_p(storage_root)
        File.write(storage_path, "dummy pdf contents")
        tenant.update!(retention_uploads_days: 1)
      end

      after do
        File.delete(storage_path) if File.exist?(storage_path)
      end

      it "deletes expired upload records and the disk file when inside UPLOAD_STORAGE_PATH" do
        conversation = create(:conversation, lms_tenant: tenant)

        Timecop.freeze(2.days.ago) do
          @upload = create(:uploaded_file, conversation: conversation, storage_path: storage_path)
        end

        described_class.new.perform

        expect(UploadedFile.where(id: @upload.id)).to be_empty
        expect(File.exist?(storage_path)).to be(false)
      end

      it "does not delete files outside UPLOAD_STORAGE_PATH" do
        conversation = create(:conversation, lms_tenant: tenant)

        # Pretend the upload's storage_path is outside the safe root.
        Timecop.freeze(2.days.ago) do
          @upload = create(:uploaded_file, conversation: conversation, storage_path: foreign_path)
        end

        # If the job tries to delete that path, the test would explode.
        expect(File).not_to receive(:delete).with(foreign_path)

        described_class.new.perform

        expect(UploadedFile.where(id: @upload.id)).to be_empty
      end

      it "leaves uploaded files with nil expires_at alone" do
        tenant.update!(retention_uploads_days: nil)
        conversation = create(:conversation, lms_tenant: tenant)
        keeper = create(:uploaded_file, conversation: conversation, storage_path: storage_path)
        expect(keeper.expires_at).to be_nil

        described_class.new.perform

        expect(UploadedFile.where(id: keeper.id)).to exist
      end
    end

    context "when a tenant's cleanup fails" do
      it "logs and continues with the other tenants" do
        other_tenant = create(:lms_tenant)
        create(:aiva_session, lms_tenant: other_tenant, expires_at: 1.hour.ago)

        # Make the first call to AivaSession.where blow up, second one work.
        original = AivaSession.method(:where)
        calls = 0
        allow(AivaSession).to receive(:where) do |*args|
          calls += 1
          raise "boom" if calls == 1
          original.call(*args)
        end

        expect(Rails.logger).to receive(:error).with(/RetentionCleanup.*failed/).at_least(:once)

        expect { described_class.new.perform }.not_to raise_error

        # Other tenant's expired session should be cleaned up.
        expect(AivaSession.where(lms_tenant_id: other_tenant.id)).to be_empty
      end
    end
  end
end
