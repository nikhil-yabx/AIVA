require "securerandom"

module Api
  module V1
    class UploadsController < ApplicationController
      # POST /api/v1/uploads
      def create
        file = params[:file]
        if file.blank?
          return render_unprocessable_with("File is required.")
        end

        max_mb    = ENV.fetch("MAX_UPLOAD_SIZE_MB", "10").to_i
        max_bytes = max_mb * 1024 * 1024
        if file.size > max_bytes
          return render_unprocessable_with("File exceeds maximum allowed size of #{max_mb}MB")
        end

        unless FileContentExtractor::SUPPORTED_TYPES.include?(file.content_type)
          return render_unprocessable_with("Unsupported file type")
        end

        conversation = find_conversation(params[:conversation_id])

        unless conversation.mode == "upload"
          return render_unprocessable_with("Conversation is not in upload mode.")
        end

        safe_filename = sanitize_filename(file.original_filename)

        begin
          extracted_text = FileContentExtractor.extract(file.tempfile.path, file.content_type)
        rescue FileContentExtractor::UnsupportedFileTypeError
          return render_unprocessable_with("Unsupported file type")
        end

        extraction_result = ClaudeExtractionService.call(text: extracted_text)

        uploaded_file = UploadedFile.new(
          conversation_id:   conversation.id,
          original_filename: safe_filename,
          content_type:      file.content_type,
          file_size:         file.size,
          storage_path:      "uploads/#{SecureRandom.uuid}/#{safe_filename}",
          processed:         true
        )

        unless uploaded_file.save
          return render json: {
            error: {
              code:    "UNPROCESSABLE",
              message: "Invalid parameters.",
              details: uploaded_file.errors.full_messages
            }
          }, status: :unprocessable_entity
        end

        dest = Rails.root.join(ENV.fetch("UPLOAD_STORAGE_PATH", "storage"), uploaded_file.storage_path).to_s
        FileUtils.mkdir_p(File.dirname(dest))
        FileUtils.cp(file.tempfile.path, dest)

        conversation.update!(
          built_json: extraction_result[:parsed] || {},
          status:     "completed"
        )

        render json: {
          upload: {
            id:                uploaded_file.id,
            original_filename: uploaded_file.original_filename,
            processed:         uploaded_file.processed,
            validation:        extraction_result[:validation]
          }
        }, status: :created
      end

      # GET /api/v1/uploads/:id
      def show
        upload = find_upload(params[:id])

        render json: {
          upload: {
            id:                upload.id,
            original_filename: upload.original_filename,
            content_type:      upload.content_type,
            file_size:         upload.file_size,
            processed:         upload.processed,
            conversation_id:   upload.conversation_id
          }
        }, status: :ok
      end

      private

      def find_conversation(id)
        scope = Conversation.where(lms_tenant_id: Current.tenant.id)
        scope = scope.where(lms_user_id: Current.user_id) unless Current.is_admin
        scope.find(id)
      end

      def find_upload(id)
        scope = UploadedFile
          .joins(:conversation)
          .where(conversations: { lms_tenant_id: Current.tenant.id })
        scope = scope.where(conversations: { lms_user_id: Current.user_id }) unless Current.is_admin
        scope.find(id)
      end

      def sanitize_filename(filename)
        File.basename(filename.to_s.gsub(/[\/\\:\*\?\"<>\|\0]/, "_"))
      end

      def render_unprocessable_with(message)
        render json: {
          error: { code: "UNPROCESSABLE", message: message }
        }, status: :unprocessable_entity
      end
    end
  end
end
