module Api
  module V1
    class MessagesController < ApplicationController
      include ActionController::Live

      # POST /api/v1/conversations/:conversation_id/messages
      def create
        conversation = find_conversation

        if conversation.mode == "upload"
          return render_unprocessable_with(
            "Use the uploads endpoint for upload-mode conversations."
          )
        end

        unless conversation.status == "in_progress"
          return render_unprocessable_with(
            "Conversation is not in progress."
          )
        end

        content = params[:content].to_s.strip
        if content.blank?
          return render_unprocessable_with("Message content is required.")
        end

        result = ClaudeChatService.call(conversation: conversation, user_message: content)

        render json: {
          message: {
            role:       "assistant",
            content:    result[:content],
            built_json: result[:built_json]
          }
        }, status: :ok
      end

      # POST /api/v1/conversations/:conversation_id/messages/create_stream
      def create_stream
        conversation = find_conversation

        if conversation.mode == "upload"
          return render_unprocessable_with(
            "Use the uploads endpoint for upload-mode conversations."
          )
        end

        unless conversation.status == "in_progress"
          return render_unprocessable_with(
            "Conversation is not in progress."
          )
        end

        content = params[:content].to_s.strip
        if content.blank?
          return render_unprocessable_with("Message content is required.")
        end

        response.headers["Content-Type"]     = "text/event-stream"
        response.headers["Cache-Control"]    = "no-cache"
        response.headers["X-Accel-Buffering"] = "no"

        begin
          result = ClaudeChatService.call(conversation: conversation, user_message: content)

          payload = {
            role:       "assistant",
            content:    result[:content],
            built_json: result[:built_json]
          }
          response.stream.write("data: #{payload.to_json}\n\n")
          response.stream.write("data: [DONE]\n\n")
        rescue StandardError
          response.stream.write("data: #{{ error: "internal" }.to_json}\n\n")
          response.stream.write("data: [DONE]\n\n")
        ensure
          response.stream.close
        end
      end

      private

      def find_conversation
        scope = Conversation.where(lms_tenant_id: Current.tenant.id)
        scope = scope.where(lms_user_id: Current.user_id) unless Current.is_admin
        scope.find(params[:conversation_id])
      end

      def render_unprocessable_with(message)
        render json: {
          error: { code: "UNPROCESSABLE", message: message }
        }, status: :unprocessable_entity
      end
    end
  end
end
