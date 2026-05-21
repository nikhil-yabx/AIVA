module Api
  module V1
    module Admin
      class LmsTenantsController < ApplicationController
        before_action :require_admin_strict!
        before_action :find_tenant, only: %i[show update destroy]

        # GET /api/v1/admin/lms_tenants
        def index
          scope = LmsTenant.order(:id)
          scope = if defined?(Kaminari)
            scope.page(params[:page]).per(20)
          else
            scope.all
          end

          render json: { lms_tenants: scope.map { |t| serialize_summary(t) } }, status: :ok
        end

        # GET /api/v1/admin/lms_tenants/:id
        def show
          render json: { lms_tenant: serialize_full(@tenant) }, status: :ok
        end

        # POST /api/v1/admin/lms_tenants
        def create
          tenant = LmsTenant.new(model_attributes(tenant_params))

          if tenant.save
            render json: { lms_tenant: serialize_full(tenant) }, status: :created
          else
            render_validation_failure(tenant)
          end
        end

        # PATCH/PUT /api/v1/admin/lms_tenants/:id
        def update
          if @tenant.update(model_attributes(tenant_params))
            render json: { lms_tenant: serialize_full(@tenant) }, status: :ok
          else
            render_validation_failure(@tenant)
          end
        end

        # DELETE /api/v1/admin/lms_tenants/:id
        def destroy
          @tenant.destroy
          head :no_content
        end

        private

        def require_admin_strict!
          render_forbidden unless Current.is_admin == true
        end

        def find_tenant
          @tenant = LmsTenant.find(params[:id])
        end

        def tenant_params
          params.require(:lms_tenant).permit(
            :host,
            :display_name,
            :introspect_path,
            :ingestion_endpoint,
            :oauth_client_id,
            :oauth_client_secret,
            :retention_conversations_days,
            :retention_uploads_days,
            aiva_admin_scope_names: []
          )
        end

        # Strip params the LmsTenant model does not accept (e.g. aiva_admin_scope_names
        # is permitted by the task brief but has no column/attribute on the model yet).
        # `oauth_client_secret` is kept — it is a virtual writer provided by attr_encrypted.
        def model_attributes(permitted)
          virtual_writers = %w[oauth_client_secret]
          column_names    = LmsTenant.column_names
          permitted.to_h.slice(*(column_names + virtual_writers))
        end

        def serialize_summary(tenant)
          {
            id:           tenant.id,
            host:         tenant.host,
            display_name: tenant.display_name,
            created_at:   tenant.created_at&.iso8601
          }
        end

        # Returns every non-secret attribute. Never includes
        # `encrypted_oauth_client_secret` or its IV.
        def serialize_full(tenant)
          {
            id:                           tenant.id,
            host:                         tenant.host,
            display_name:                 tenant.display_name,
            oauth_client_id:              tenant.oauth_client_id,
            introspect_path:              tenant.introspect_path,
            ingestion_endpoint:           tenant.ingestion_endpoint,
            retention_conversations_days: tenant.retention_conversations_days,
            retention_uploads_days:       tenant.retention_uploads_days,
            retention_sessions_days:      tenant.retention_sessions_days,
            created_at:                   tenant.created_at&.iso8601,
            updated_at:                   tenant.updated_at&.iso8601
          }
        end

        def render_validation_failure(record)
          render json: {
            error: {
              code:    "UNPROCESSABLE",
              message: "Invalid parameters.",
              details: record.errors.full_messages
            }
          }, status: :unprocessable_entity
        end
      end
    end
  end
end
