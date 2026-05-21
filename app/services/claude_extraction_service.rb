require "json"
require_relative "prompts/extraction_system_prompt"

class ClaudeExtractionService
  JSON_BLOCK_REGEX = /```json\s*(\{.*?\})\s*```/m

  def self.call(text:)
    new(text: text).call
  end

  def initialize(text:)
    @text = text
  end

  def call
    raw_response = ask_claude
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

  def ask_claude
    client = Anthropic::Client.new(access_token: ENV.fetch("ANTHROPIC_API_KEY"))
    response = Timeout.timeout(120) do
      client.messages(
        parameters: {
          model: ENV.fetch("CLAUDE_EXTRACTION_MODEL", "claude-opus-4-7"),
          max_tokens: 4096,
          system: Prompts::EXTRACTION_SYSTEM_PROMPT,
          messages: [{ role: "user", content: @text }]
        }
      )
    end
    extract_text(response)
  end

  def extract_text(response)
    content = response.is_a?(Hash) ? (response["content"] || response[:content]) : nil
    raise "Unexpected Anthropic response shape: #{response.inspect}" if content.blank?

    text_blocks = content.select do |block|
      type = block["type"] || block[:type]
      type == "text"
    end
    text_blocks.map { |block| block["text"] || block[:text] }.join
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
