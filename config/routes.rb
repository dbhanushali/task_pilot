Rails.application.routes.draw do
  post "/api/v1/registrations", to: Registration::ApiEndpoint, format: false
  get TaskPilot::RegistrationTransport::POLICIES_PATH, to: Registration::PolicyApi.method(:index), format: false
  get "#{TaskPilot::RegistrationTransport::POLICIES_PATH}/:document", to: Registration::PolicyApi.method(:document),
    constraints: { document: /terms|privacy/ }, format: false
  post TaskPilot::RegistrationTransport::RESEND_PATH, to: Registration::VerificationApi.method(:resend), format: false
  get TaskPilot::RegistrationTransport::VERIFICATION_PATH, to: Registration::VerificationApi.method(:landing), format: false
  post TaskPilot::RegistrationTransport::VERIFICATION_PATH, to: Registration::VerificationApi.method(:confirm), format: false
  post TaskPilot::RegistrationTransport::CANCELLATION_PATH, to: Registration::VerificationApi.method(:cancel), format: false

  get "/register", to: "registrations#new", as: :registration, format: false
  post "/register", to: "registrations#create", format: false
  get "/register/check-email", to: "registrations#check_email", as: :registration_check_email, format: false
  post "/register/resend", to: "registrations#resend_email", as: :registration_resend, format: false
  get "/register/verify", to: "registrations#verify", as: :registration_verification, format: false
  post "/register/verify", to: "registrations#confirm_verification", format: false
  post "/register/cancel", to: "registrations#cancel_registration", as: :registration_cancellation, format: false
  get "/register/policies/:kind/:publication_id", to: "registrations#policy", as: :registration_policy,
    constraints: { kind: /terms|privacy/, publication_id: /\d+/ }, format: false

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
