module Api
  module V1
    class ConversationsController < ApplicationController
      # POST /api/v1/conversations
      def create
        mode = params[:mode].presence || "chat"

        conversation = Conversation.new(
          lms_tenant:  Current.tenant,
          lms_user_id: Current.user_id,
          mode:        mode,
          status:      "in_progress",
          built_json:  {}
        )

        if conversation.save
          attach_upload_if_present(conversation)
          render json: { conversation: serialize_summary(conversation) }, status: :created
        else
          render json: {
            error: {
              code:    "UNPROCESSABLE",
              message: "Invalid parameters.",
              details: conversation.errors.full_messages
            }
          }, status: :unprocessable_entity
        end
      end

      # GET /api/v1/conversations/:id
      def show
        conversation = find_conversation
        render json: { conversation: serialize_full(conversation) }, status: :ok
      end

      # GET /api/v1/conversations/:id/json_preview
      def json_preview
        conversation = find_conversation
        render json: { json: conversation.built_json || {} }, status: :ok
      end

      private

      def find_conversation
        scope = Conversation.includes(:messages).where(lms_tenant_id: Current.tenant.id)
        scope = scope.where(lms_user_id: Current.user_id) unless Current.is_admin
        scope.find(params[:id])
      end

      def attach_upload_if_present(conversation)
        upload_id = params[:upload_id]
        return if upload_id.blank?
        return unless conversation.mode == "upload"

        upload = UploadedFile
          .joins(:conversation)
          .where(conversations: { lms_tenant_id: Current.tenant.id })
          .find_by(id: upload_id)
        return unless upload

        upload.update(conversation_id: conversation.id)
      end

      def serialize_summary(conversation)
        {
          id:         conversation.id,
          mode:       conversation.mode,
          status:     conversation.status,
          created_at: conversation.created_at.iso8601
        }
      end

      def serialize_full(conversation)
        messages = conversation.messages.ordered.map do |msg|
          {
            id:         msg.id,
            role:       msg.role,
            content:    msg.content,
            created_at: msg.created_at.iso8601
          }
        end

        {
          id:         conversation.id,
          mode:       conversation.mode,
          status:     conversation.status,
          built_json: conversation.built_json || {},
          messages:   messages
        }
      end
    end
  end
end
