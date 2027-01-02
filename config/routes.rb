Rails.application.routes.draw do
  devise_for :users, controllers: {
    sessions: "users/sessions",
    registrations: "users/registrations"
  }
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # ログイン前トップ画面
  root "pages#home"

  # ログイン後トップ画面
  get "dashboard" => "pages#dashboard", as: :dashboard
  resources :consultations, only: %i[ create show ] do
    resources :questions, only: :create
    resources :hypotheses, only: :create
    resources :feedbacks, only: :create
    resources :corrections, only: :create
    resources :coping_proposals, only: :create
    resources :coping_responses, only: :create
    resources :answers, only: :create
    resources :confirmed_facts, only: %i[ create update ]
    resource :ending, only: :create
  end

  get "account_settings" => "account_settings#show", as: :account_settings
  get "account_settings/withdrawal" => "account_settings#withdrawal", as: :withdrawal
  resource :email_change, only: %i[ edit update ]
  resource :password_change, only: %i[ edit update ]
end
