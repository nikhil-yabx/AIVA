require "json"
require_relative "prompts/extraction_system_prompt"

class GroqExtractionService
  JSON_BLOCK_REGEX = /```json\s*(\{.*?\})\s*```/m

  def self.call(text:)
    new(text: text).call
  end

  def initialize(text:)
    @text = text
  end

  def call
    raw_response = ask_groq
    json_string = extract_json_block(raw_response)

    return no_json_block_result if json_string.nil?

    begin
      parsed = JSON.parse(json_string)
    rescue JSON::ParserError
      return parse_failure_result(json_string)
    end

    {
      raw_json: json_string,
      parsed: parsed,
      validation: IngestionSchemaValidator.validate(parsed)
    }
  end

  private

  def ask_groq
    response = Timeout.timeout(120) do
      GROQ_CLIENT.chat(
        parameters: {
          model: ENV.fetch("GROQ_EXTRACTION_MODEL", "llama-3.3-70b-versatile"),
          max_tokens: 4096,
          messages: [
            { role: "system", content: Prompts::EXTRACTION_SYSTEM_PROMPT },
            { role: "user", content: @text }
          ]
        }
      )
    end
    extract_text(response)
  end

  def extract_text(response)
    response.dig("choices", 0, "message", "content").tap do |text|
      raise "Unexpected Groq response shape: #{response.inspect}" if text.blank?
    end
  end

  def extract_json_block(text)
    match = text.match(JSON_BLOCK_REGEX)
    match && match[1]
  end

  def no_json_block_result
    {
      raw_json: nil,
      parsed: nil,
      validation: { valid: false, missing_fields: [], errors: ["No JSON block in response"] }
    }
  end

  def parse_failure_result(json_string)
    {
      raw_json: json_string,
      parsed: nil,
      validation: { valid: false, missing_fields: [], errors: ["Could not parse extracted JSON"] }
    }
  end
end
