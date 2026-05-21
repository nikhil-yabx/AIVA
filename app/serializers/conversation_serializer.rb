module ConversationSerializer
  module_function

  def full(conversation)
    {
      id: conversation.id,
      mode: conversation.mode,
      status: conversation.status,
      built_json: conversation.built_json,
      created_at: conversation.created_at,
      expires_at: conversation.expires_at
    }
  end
end
