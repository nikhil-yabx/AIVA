class Current < ActiveSupport::CurrentAttributes
  attribute :session, :tenant, :user_id, :is_admin
end
