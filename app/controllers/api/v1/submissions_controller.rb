module Api
  module V1
    class SubmissionsController < ApplicationController
      # POST /api/v1/submissions
      def create
        conversation_id = params[:conversation_id]
        if conversation_id.blank?
          return render_unprocessable_with("conversation_id is required")
        end

        conversation = find_conversation(conversation_id)

        unless conversation.status == "completed"
          return render_unprocessable_with("Conversation must be completed before submission")
        end

        if conversation.built_json.blank?
          return render_unprocessable_with("No data to submit")
        end

        result = LmsSubmissionService.call(conversation: conversation, session: Current.session)

        if result[:success]
          render json: {
            submission: {
              conversation_id: conversation.id,
              status:          result[:status],
              lms_response:    result[:body]
            }
          }, status: :ok
        else
          render json: {
            error: {
              code:    "SUBMISSION_FAILED",
              message: "LMS rejected the submission",
              details: result[:body]
            }
          }, status: :unprocessable_entity
        end
      rescue LmsSubmissionService::GatewayError
        render json: {
          error: {
            code:    "GATEWAY_ERROR",
            message: "LMS is unreachable"
          }
        }, status: :bad_gateway
      end

      private

      def find_conversation(id)
        scope = Conversation.where(lms_tenant_id: Current.tenant.id)
        scope = scope.where(lms_user_id: Current.user_id) unless Current.is_admin
        scope.find(id)
      end

      def render_unprocessable_with(message)
        render json: {
          error: { code: "UNPROCESSABLE", message: message }
        }, status: :unprocessable_entity
      end
    end
  end
end
