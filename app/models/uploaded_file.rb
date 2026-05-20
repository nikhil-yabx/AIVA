class UploadedFile < ApplicationRecord
  belongs_to :conversation

  validates :original_filename, presence: true
  validates :content_type, presence: true
  validates :content_type, inclusion: { in: FileContentExtractor::SUPPORTED_TYPES, message: "is not an allowed file type" }
  validates :file_size, presence: true, numericality: { greater_than: 0 }
  validates :storage_path, presence: true

  before_create :set_expires_at

  private

  def set_expires_at
    days = conversation&.lms_tenant&.retention_uploads_days
    self.expires_at = Time.current + days.days if days
  end
end
