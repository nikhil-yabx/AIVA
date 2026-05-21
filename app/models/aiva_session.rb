class AivaSession < ApplicationRecord
  belongs_to :lms_tenant

  attr_encrypted :lms_token,
    key: ->(_obj) { Rails.application.secret_key_base[0..31] }

  validates :lms_user_id, presence: true
  validates :expires_at, presence: true

  def expired?
    expires_at < Time.current
  end
end
