module Api
  module V1
    module Admin
      class ConfigController < ApplicationController
        before_action :require_admin!

        # GET /api/v1/admin/config
        def show
          render json: { config: serialize_config(Current.tenant) }, status: :ok
        end

        # PATCH /api/v1/admin/config
        def update
          tenant = Current.tenant

          if tenant.update(config_params)
            render json: { config: serialize_config(tenant) }, status: :ok
          else
            render json: {
              error: {
                code:    "UNPROCESSABLE",
                message: "Invalid configuration.",
                details: tenant.errors.full_messages
              }
            }, status: :unprocessable_entity
          end
        end

        private

        def config_params
          permitted = params.require(:config).permit(
            :retention_conversations_days,
            :retention_uploads_days,
            :ingestion_endpoint,
            :introspect_path,
            aiva_admin_scope_names: []
          )

          # Drop unsupported attributes so the update does not raise
          # ActiveModel::UnknownAttributeError on schemas that haven't
          # added the column yet.
          permitted.to_h.symbolize_keys.select do |key, _|
            LmsTenant.column_names.include?(key.to_s) || LmsTenant.method_defined?("#{key}=")
          end
        end

        def serialize_config(tenant)
          {
            retention_conversations_days: tenant.retention_conversations_days,
            retention_uploads_days:       tenant.retention_uploads_days,
            aiva_admin_scope_names:       tenant.respond_to?(:aiva_admin_scope_names) ? tenant.aiva_admin_scope_names : nil,
            ingestion_endpoint:           tenant.ingestion_endpoint,
            introspect_path:              tenant.introspect_path
          }
        end
      end
    end
  end
end
