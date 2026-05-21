module MessageSerializer
  module_function

  def as_json(message)
    {
      id: message.id,
      role: message.role,
      content: message.content,
      created_at: message.created_at
    }
  end
end
