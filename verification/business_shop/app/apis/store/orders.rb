# frozen_string_literal: true

module Store
  class Orders < Grape::API
    include Defaults

    params { requires :reference, type: String }
    get "/lookup" do
      order = Order.find_by(reference: params[:reference])
      fail_with!(404) if order.nil?
      present order, with: OrderEntity
    end
  end
end
