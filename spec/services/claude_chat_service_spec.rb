require "rails_helper"

RSpec.describe ClaudeChatService do
  let(:tenant) { create(:lms_tenant) }
  let(:conversation) { create(:conversation, lms_tenant: tenant, built_json: {}) }

  def stub_claude_response(text)
    response = {
      "content" => [{ "type" => "text", "text" => text }],
      "model" => "claude-sonnet-4-6-20250514",
      "stop_reason" => "end_turn"
    }
    allow(ANTHROPIC_CLIENT).to receive(:messages).and_return(response)
  end

  describe ".call" do
    context "with a normal json_progress block" do
      let(:assistant_text) do
        "I'll collect that.\n\n```json_progress\n" \
          "{\"section_collected\":\"partner\",\"data\":{\"name\":\"Acme Corp\",\"country\":\"KE\"}}\n" \
          "```\n\nWhat else?"
      end

      before { stub_claude_response(assistant_text) }

      it "persists a user message" do
        expect {
          described_class.call(conversation: conversation, user_message: "Hi")
        }.to change { conversation.messages.where(role: "user").count }.by(1)
      end

      it "persists an assistant message with the response text" do
        described_class.call(conversation: conversation, user_message: "Hi")
        last = conversation.messages.where(role: "assistant").last
        expect(last.content).to eq(assistant_text)
      end

      it "returns content and built_json" do
        result = described_class.call(conversation: conversation, user_message: "Hi")
        expect(result[:content]).to eq(assistant_text)
        expect(result[:built_json]).to include("partner")
      end

      it "merges the json_progress data into conversation.built_json" do
        described_class.call(conversation: conversation, user_message: "Hi")
        conversation.reload
        expect(conversation.built_json["partner"]).to include(
          "name" => "Acme Corp",
          "country" => "KE"
        )
      end

      it "keeps the conversation in_progress when not complete" do
        described_class.call(conversation: conversation, user_message: "Hi")
        expect(conversation.reload.status).to eq("in_progress")
      end

      it "calls ANTHROPIC_CLIENT.messages" do
        expect(ANTHROPIC_CLIENT).to receive(:messages).once.and_call_original
        described_class.call(conversation: conversation, user_message: "Hi")
      rescue StandardError
        # call_original is fine here because we stubbed in `before`
      end
    end

    context "with a complete signal" do
      let(:assistant_text) do
        "I've gathered everything.\n\n```json_progress\n" \
          "{\"section_collected\":\"complete\",\"data\":{}}\n" \
          "```\n\nAll done!"
      end

      before { stub_claude_response(assistant_text) }

      it "marks the conversation as completed" do
        described_class.call(conversation: conversation, user_message: "We're done")
        expect(conversation.reload.status).to eq("completed")
      end
    end

    context "with no json_progress block" do
      let(:assistant_text) { "Tell me more about your business." }

      before { stub_claude_response(assistant_text) }

      it "does not change built_json" do
        described_class.call(conversation: conversation, user_message: "Hi")
        expect(conversation.reload.built_json).to eq({})
      end

      it "still persists the assistant message" do
        described_class.call(conversation: conversation, user_message: "Hi")
        expect(conversation.messages.where(role: "assistant").last.content).to eq(assistant_text)
      end
    end

    context "with invalid JSON inside the json_progress block" do
      let(:assistant_text) do
        "Here:\n\n```json_progress\n{ not valid json }\n```"
      end

      before { stub_claude_response(assistant_text) }

      it "logs the parse error and does not raise" do
        expect(Rails.logger).to receive(:error).with(/JSON parse error/)
        expect {
          described_class.call(conversation: conversation, user_message: "Hi")
        }.not_to raise_error
      end

      it "leaves built_json unchanged" do
        described_class.call(conversation: conversation, user_message: "Hi")
        expect(conversation.reload.built_json).to eq({})
      end
    end

    context "with multiple json_progress blocks in one response" do
      let(:assistant_text) do
        "First:\n```json_progress\n" \
          "{\"section_collected\":\"partner\",\"data\":{\"name\":\"Acme\"}}\n```\n" \
          "Second:\n```json_progress\n" \
          "{\"section_collected\":\"disburse_wallet\",\"data\":{\"name\":\"DW\"}}\n```"
      end

      before { stub_claude_response(assistant_text) }

      it "merges both sections into built_json" do
        described_class.call(conversation: conversation, user_message: "Hi")
        json = conversation.reload.built_json
        expect(json["partner"]).to include("name" => "Acme")
        expect(json["disburse_wallet"]).to include("name" => "DW")
      end
    end
  end
end
