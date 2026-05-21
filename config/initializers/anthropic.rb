ANTHROPIC_CLIENT = Anthropic::Client.new(
  access_token: ENV.fetch("ANTHROPIC_API_KEY") do
    raise KeyError, "ANTHROPIC_API_KEY is required" if Rails.env.production?
    "test"
  end
)
