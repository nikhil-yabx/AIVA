require "rails_helper"

RSpec.describe Message, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:conversation) }
  end

  describe "validations" do
    subject { build(:message) }

    it { is_expected.to validate_inclusion_of(:role).in_array(Message::ROLES) }
    it { is_expected.to validate_presence_of(:content) }
  end

  describe "constants" do
    it "defines roles" do
      expect(Message::ROLES).to eq(%w[user assistant system])
    end
  end

  describe ".ordered" do
    it "returns messages ordered by created_at ascending" do
      conversation = create(:conversation)
      first  = create(:message, conversation: conversation, created_at: 2.minutes.ago)
      second = create(:message, conversation: conversation, created_at: 1.minute.ago)
      third  = create(:message, conversation: conversation, created_at: Time.current)

      expect(conversation.messages.ordered.to_a).to eq([first, second, third])
    end
  end

  describe "factory traits" do
    it ":assistant role" do
      expect(build(:message, :assistant).role).to eq("assistant")
    end

    it ":system role" do
      expect(build(:message, :system).role).to eq("system")
    end
  end
end
