class Conversation < ApplicationRecord
  belongs_to :lms_tenant
  has_many :messages, dependent: :destroy
  has_many :uploaded_files, dependent: :destroy

  MODES = %w[chat upload].freeze
  STATUSES = %w[in_progress completed submitted failed].freeze

  validates :lms_user_id, presence: true
  validates :mode, inclusion: { in: MODES }
  validates :status, inclusion: { in: STATUSES }

  before_create :set_expires_at

  private

  def set_expires_at
    days = lms_tenant&.retention_conversations_days
    self.expires_at = Time.current + days.days if days
  end
end
