require "json"
require_relative "prompts/chat_system_prompt"

class ClaudeChatService
  JSON_PROGRESS_REGEX = /```json_progress\s*(\{.*?\})\s*```/m

  def self.call(conversation:, user_message:)
    new(conversation: conversation, user_message: user_message).call
  end

  def initialize(conversation:, user_message:)
    @conversation = conversation
    @user_message = user_message
  end

  def call
    persist_user_message
    response_text = ask_claude
    extract_and_merge_json(response_text)
    assistant_message = persist_assistant_message(response_text)

    {
      content: response_text,
      built_json: @conversation.built_json
    }
  end

  private

  def persist_user_message
    @conversation.messages.create!(role: "user", content: @user_message)
  end

  def ask_claude
    client = Anthropic::Client.new(access_token: ENV.fetch("ANTHROPIC_API_KEY"))
    response = Timeout.timeout(120) do
      client.messages(
        parameters: {
          model: ENV.fetch("CLAUDE_CHAT_MODEL", "claude-sonnet-4-6"),
          max_tokens: 2048,
          system: Prompts::CHAT_SYSTEM_PROMPT,
          messages: history_for_api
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

  def history_for_api
    @conversation.messages.ordered.map do |msg|
      { role: msg.role, content: msg.content }
    end
  end

  def extract_and_merge_json(text)
    matches = text.scan(JSON_PROGRESS_REGEX)
    return if matches.empty?

    merged = (@conversation.built_json || {}).with_indifferent_access
    matches.each do |match|
      parsed = JSON.parse(match.first)
      section = parsed["section_collected"]
      data    = parsed["data"]
      next if section.blank? || section == "complete" || data.blank?
      merged[section] = data
    end
    @conversation.update!(built_json: merged)
  rescue JSON::ParserError
    # If any block is malformed, skip silently - the assistant message is still persisted
    # and the operator can correct via the next turn. We do not want a bad JSON block to
    # cost the operator their reply.
    nil
  end

  def persist_assistant_message(text)
    @conversation.messages.create!(role: "assistant", content: text)
  end
end
