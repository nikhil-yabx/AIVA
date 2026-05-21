class LmsTenant < ApplicationRecord
  has_many :conversations, dependent: :destroy
  has_many :aiva_sessions, dependent: :destroy

  attr_encrypted :oauth_client_secret,
    key: ->(_obj) { Rails.application.secret_key_base[0..31] }

  validates :host, presence: true, uniqueness: true,
    format: { with: /\A[a-z0-9]+([\-\.]{1}[a-z0-9]+)*\.[a-z]{2,}\z/i,
              message: "must be a valid domain (e.g. orange.lms.com)" }
  validates :display_name, presence: true
  validates :introspect_path, presence: true
  validates :ingestion_endpoint, presence: true
  validates :retention_conversations_days, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :retention_uploads_days, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :retention_sessions_days, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true

  def introspect_url
    "https://#{host}#{introspect_path}"
  end

  def ingestion_url
    "https://#{host}#{ingestion_endpoint}"
  end
end
