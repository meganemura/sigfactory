Rails.application.routes.draw do
  resources :orders, only: :show
  resources :k_pages, :k_sessions
  resources :k_api do
    post :bulk, on: :collection
  end
end
