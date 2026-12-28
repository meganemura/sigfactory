Rails.application.routes.draw do
  resources :orders, only: :show
  resources :k_orders do
    collection { get :stream; get :rows; post :up }
  end
end
