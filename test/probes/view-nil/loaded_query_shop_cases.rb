# frozen_string_literal: true

# The page reads the order found by id. A different query may return nil.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "insert" => [["app/models/order.rb", "  belongs_to :customer", "  def self.first! = order(:id).first\n"]],
  "write" => {
    "app/controllers/receipts_controller.rb" => <<~RUBY,
      class ReceiptsController < ActionController::Base
        before_action :set_order, only: :show
        def show = nil
        def new
          @order = Order.new
        end
        private
        def set_order
          @order = Order.find(params[:id])
        end
      end
    RUBY
    "app/views/receipts/show.html.erb" => "<%= @order.note %>\n<%= @order.created_att %>\n",
    "app/views/receipts/new.html.erb" => "<%= @order.note %>\n"
  }
}.freeze
CASES = [
  ["The query the page does not call may return nil", nil, "nil", "Order.first!"]
].freeze
