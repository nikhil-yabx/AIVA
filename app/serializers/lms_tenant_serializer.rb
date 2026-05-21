module LmsTenantSerializer
  module_function

  def summary(tenant)
    {
      id: tenant.id,
      host: tenant.host,
      display_name: tenant.display_name,
      created_at: tenant.created_at
    }
  end

  def full(tenant)
    {
      id: tenant.id,
      host: tenant.host,
      display_name: tenant.display_name,
      oauth_client_id: tenant.oauth_client_id,
      introspect_path: tenant.introspect_path,
      ingestion_endpoint: tenant.ingestion_endpoint,
      retention_conversations_days: tenant.retention_conversations_days,
      retention_uploads_days: tenant.retention_uploads_days,
      retention_sessions_days: tenant.retention_sessions_days,
      created_at: tenant.created_at
    }
  end
end
