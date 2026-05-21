require "json"
require_relative "prompts/chat_system_prompt"

class GroqChatService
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
    response_text = ask_groq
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

  def ask_groq
    response = Timeout.timeout(120) do
      GROQ_CLIENT.chat(
        parameters: {
          model: ENV.fetch("GROQ_CHAT_MODEL", "llama-3.3-70b-versatile"),
          max_tokens: 2048,
          messages: [
            { role: "system", content: Prompts::CHAT_SYSTEM_PROMPT },
            *history_for_api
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
      if section == "complete"
        @conversation.update!(status: "completed")
        next
      end
      next if section.blank? || data.blank?
      merged[section] = data
    end
    @conversation.update!(built_json: merged)
  rescue JSON::ParserError => e
    Rails.logger.error("[GroqChatService] JSON parse error in response: #{e.message}")
    nil
  end

  def persist_assistant_message(text)
    @conversation.messages.create!(role: "assistant", content: text)
  end
end
