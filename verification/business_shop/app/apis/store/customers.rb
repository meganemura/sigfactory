# frozen_string_literal: true

module Store
  class Customers < Grape::API
    include Defaults

    params { requires :id, type: Integer }
    get "/:id/name" do
      customer = Customer.find_by(name: params[:id].to_s)
      fail_with!(404) if customer.nil?
      { name: customer.nmae } # bug: nmae - customer name
    end
  end
end
