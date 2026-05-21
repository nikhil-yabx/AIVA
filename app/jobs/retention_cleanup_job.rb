class RetentionCleanupJob < ApplicationJob
  queue_as :cleanup

  def perform
    LmsTenant.find_each do |tenant|
      cleanup_tenant(tenant)
    rescue StandardError => e
      Rails.logger.error(
        "[RetentionCleanup] tenant=#{tenant.id} failed: #{e.class}: #{e.message}"
      )
    end
  end

  private

  def cleanup_tenant(tenant)
    now = Time.current

    sessions_deleted = AivaSession
      .where(lms_tenant_id: tenant.id)
      .where("expires_at < ?", now)
      .delete_all

    conversations_deleted = Conversation
      .where(lms_tenant_id: tenant.id)
      .where.not(expires_at: nil)
      .where("expires_at < ?", now)
      .delete_all

    uploads_deleted = delete_expired_uploads_for(tenant, now)

    Rails.logger.info(
      "[RetentionCleanup] tenant=#{tenant.id} " \
      "sessions=#{sessions_deleted} " \
      "conversations=#{conversations_deleted} " \
      "uploads=#{uploads_deleted}"
    )
  end

  def delete_expired_uploads_for(tenant, now)
    storage_root = ENV.fetch("UPLOAD_STORAGE_PATH", "storage")
    count = 0

    UploadedFile
      .joins(:conversation)
      .where(conversations: { lms_tenant_id: tenant.id })
      .where.not(expires_at: nil)
      .where("uploaded_files.expires_at < ?", now)
      .find_each do |upload|
        safely_delete_disk_file(upload.storage_path, storage_root)
        upload.delete
        count += 1
      end

    count
  end

  def safely_delete_disk_file(storage_path, storage_root)
    return if storage_path.blank?
    return unless storage_path.start_with?(storage_root)

    File.delete(storage_path) if File.exist?(storage_path)
  rescue StandardError => e
    Rails.logger.warn(
      "[RetentionCleanup] failed to delete file #{storage_path}: #{e.class}: #{e.message}"
    )
  end
end
