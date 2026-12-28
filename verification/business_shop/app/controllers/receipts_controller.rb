# frozen_string_literal: true

class ReceiptsController < ActionController::Base
  before_action :load_order

  def show
    render plain: @order.referance # bug: referance - receipt reference
  end

  private

  def load_order
    @order = Order.find_by(id: params[:id])
    head :not_found unless @order
  end
end
