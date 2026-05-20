Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check
  get "health", to: proc { [200, {}, [{ status: "ok" }.to_json]] }

  namespace :api do
    namespace :v1 do
      # Auth
      post "auth/callback",  to: "auth#callback"
      post "auth/refresh",   to: "auth#refresh"

      # Conversations + messages
      resources :conversations, only: %i[create show] do
        member do
          get :json_preview
        end
        resources :messages, only: %i[create] do
          collection { post :create_stream }
        end
      end

      # Uploads
      resources :uploads, only: %i[create show]

      # Submissions
      resources :submissions, only: %i[create]

      # Admin
      namespace :admin do
        resources :lms_tenants
        resource  :config, only: %i[show update], controller: "config"
      end
    end
  end
end
