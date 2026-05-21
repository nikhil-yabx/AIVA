require "vcr"

VCR.configure do |config|
  config.cassette_library_dir = Rails.root.join("spec/cassettes").to_s
  config.hook_into :webmock
  config.default_cassette_options = {
    record: :none,
    match_requests_on: %i[method host path]
  }
  config.filter_sensitive_data("<ANTHROPIC_API_KEY>") { ENV["ANTHROPIC_API_KEY"] }
  config.configure_rspec_metadata!
  config.ignore_localhost = true
end
