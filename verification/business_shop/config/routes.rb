# frozen_string_literal: true

Rails.application.routes.draw do
  mount Store::Orders => "/orders"
  mount Store::Customers => "/customers"
  resources :receipts, only: :show
end
