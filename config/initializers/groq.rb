GROQ_CLIENT = OpenAI::Client.new(
  access_token: ENV.fetch("GROQ_API_KEY") do
    raise KeyError, "GROQ_API_KEY is required" if Rails.env.production?
    "test"
  end,
  uri_base: "https://api.groq.com/openai/v1/"
)
