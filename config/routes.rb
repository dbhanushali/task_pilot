Rails.application.routes.draw do
  # Register the Warden mapping without exposing Devise's login or token-only routes.
  devise_for :users, only: :passwords, controllers: { passwords: "users/passwords" }, skip_helpers: true

  devise_scope :user do
    get "/password/new", to: "users/passwords#new", as: :new_password
    post "/password", to: "users/passwords#create", as: :create_password
    get "/password/edit", to: "users/passwords#edit", as: :edit_password
    put "/password", to: "users/passwords#update"
    patch "/password", to: "users/passwords#update"
    get "/account/password/edit", to: "users/passwords#change", as: :change_password
    patch "/account/password", to: "users/passwords#update_password", as: :update_password
    get "/account/sessions", to: "users/sessions#index", as: :account_sessions
    delete "/account/sessions/:id", to: "users/sessions#destroy", as: :account_session
    delete "/account/sessions", to: "users/sessions#destroy_all", as: :revoke_all_account_sessions
  end

  if Rails.env.development? || Rails.env.test?
    scope "api-docs", controller: "api/v1/documentation", format: false do
      get "/", action: :index, as: :api_docs
      get "v1/openapi.json", action: :openapi, as: :openapi_v1
    end

    # Serve only the static files used by the nonce-protected documentation page.
    assets = Rack::Files.new(Rswag::Ui.config.assets_root)
    get "api-docs/swagger-ui.css", to: ->(env) { assets.call(env.merge("PATH_INFO" => "/swagger-ui.css")) },
      as: :swagger_stylesheet, format: false
    get "api-docs/swagger-ui-bundle.js", to: ->(env) { assets.call(env.merge("PATH_INFO" => "/swagger-ui-bundle.js")) },
      as: :swagger_javascript, format: false
  end

  namespace :api, format: false do
    namespace :v1 do
      post "sessions", to: "sessions#create"
      post "registrations", to: "registrations#create"
      post "passwords", to: "passwords#create"
      put "passwords", to: "passwords#update"
      get "me", to: "me#show"
      get "admin", to: "admin#index"
      resource :account, only: [] do
        post "deactivate", to: "accounts#deactivate"
        post "request_deletion", to: "accounts#request_deletion"
        post "confirm_deletion", to: "accounts#confirm_deletion"
        post "cancel_deletion", to: "accounts#cancel_deletion"
      end
      resources :users, only: %i[index show update], controller: "users" do
        member do
          post "deactivate", to: "users#deactivate"
          post "reactivate", to: "users#reactivate"
          post "suspend", to: "users#suspend"
          post "restore", to: "users#restore"
          post "cancel_deletion", to: "users#cancel_deletion"
          post "purge", to: "users#purge"
        end
      end
      resources :roles, only: %i[index show create update destroy], controller: "roles"
      resources :permissions, only: %i[index], controller: "permissions"
      resources :role_assignments, only: %i[create destroy], controller: "role_assignments"
      resources :areas, only: %i[index show create update destroy], controller: "areas" do
        member do
          post :archive
          post :unarchive
          post :restore
          post :restore_archived
          post :soft_delete
          post :restore_deleted
          post :recover
          post :purge
          post :permanent
          post :permanently_delete
          post :duplicate
          post :copy
          post :merge
          delete :permanent, action: :purge
        end
        collection do
          post :merge
        end
      end
      scope "registrations", as: :registration do
        get "policies", to: "registration_policies#index"
        get "policies/:document", to: "registration_policies#show", as: :policy, constraints: { document: /terms|privacy/ }
        get "verification", to: "registration_verifications#show"
        post "verification", to: "registration_verifications#create"
        post "resend", to: "registration_verifications#resend"
      end
    end
  end

  get "/register", to: "registrations#new", as: :registration, format: false
  post "/register", to: "registrations#create", format: false
  get "/register/check-email", to: "registrations#check_email", as: :registration_check_email, format: false
  post "/register/resend", to: "registrations#resend_email", as: :registration_resend, format: false
  get "/register/verify", to: "registrations#verify", as: :registration_verification, format: false
  get "/register/verify/:token", to: "registrations#verify_token", as: :registration_verification_token,
    constraints: { token: %r{[^/]{1,256}} }, format: false
  get "/register/policies/:kind/:publication_id", to: "registrations#policy", as: :registration_policy,
    constraints: { kind: /terms|privacy/, publication_id: /\d+/ }, format: false
  get "/terms", to: "registrations#policy", defaults: { kind: "terms" }, as: :terms, format: false
  get "/privacy", to: "registrations#policy", defaults: { kind: "privacy" }, as: :policies, format: false

  get "/login", to: "sessions#new", as: :login, format: false
  delete "/logout", to: "sessions#destroy", as: :logout, format: false
  get "/dashboard", to: "dashboard#index", as: :dashboard, format: false
  get "/admin", to: "admin#index", as: :admin, format: false
  get "/account/security", to: "security_events#index", as: :account_security
  get "/account/security_events", to: "security_events#index", as: :account_security_events
  get "/account/audit_logs", to: "security_events#index", as: :account_audit_logs
  get "/account/login_history", to: "security_events#index", as: :account_login_history

  namespace :admin, path: "admin" do
    resources :audit_logs, only: %i[index], controller: "audit_logs" do
      collection do
        post :purge_expired
      end
    end
    get "security_events", to: "audit_logs#index", as: :security_events
    get "login_history", to: "audit_logs#index", as: :login_history
    get "audit_log", to: "audit_logs#index", as: :audit_log
    resources :users, only: %i[index], controller: "users" do
      member do
        post :deactivate
        post :reactivate
        post :suspend
        post :restore
        post :cancel_deletion
        post :purge
      end
    end
  end
  get "/account", to: "accounts#show", as: :account, format: false
  post "/account/deactivate", to: "accounts#deactivate", as: :deactivate_account, format: false
  post "/account/request_deletion", to: "accounts#request_deletion", as: :request_account_deletion, format: false
  post "/account/confirm_deletion", to: "accounts#confirm_deletion", as: :confirm_account_deletion, format: false
  post "/account/cancel_deletion", to: "accounts#cancel_deletion", as: :cancel_account_deletion, format: false

  resources :organizations, only: %i[index show], controller: "organizations" do
    member do
      post :switch
      post :select
    end
    collection do
      post :switch
      post :select
    end
  end

  resources :areas, controller: "areas" do
    member do
      post :archive
      post :unarchive
      post :restore
      post :restore_archived
      post :soft_delete
      post :restore_deleted
      post :recover
      post :purge
      post :permanent
      post :permanently_delete
      post :duplicate
      post :merge
    end
    collection do
      post :merge
    end
  end

  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # Defines the root path route ("/")
  # root "posts#index"
end
