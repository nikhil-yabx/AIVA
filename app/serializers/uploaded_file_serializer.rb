module UploadedFileSerializer
  module_function

  def as_json(file)
    {
      id: file.id,
      original_filename: file.original_filename,
      content_type: file.content_type,
      file_size: file.file_size,
      processed: file.processed,
      conversation_id: file.conversation_id,
      created_at: file.created_at
    }
  end
end
