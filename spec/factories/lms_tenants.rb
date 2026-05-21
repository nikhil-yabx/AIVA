FactoryBot.define do
  factory :lms_tenant do
    host                { "#{Faker::Internet.domain_word}.lms.com" }
    display_name        { Faker::Company.name }
    oauth_client_id     { "aiva_client" }
    oauth_client_secret { Faker::Alphanumeric.alphanumeric(number: 32) }
    introspect_path     { "/oauth/introspect" }
    ingestion_endpoint  { "/api/v1/admin/setup/ingest" }
    retention_conversations_days { nil }
    retention_uploads_days       { nil }
    retention_sessions_days      { nil }
  end
end
