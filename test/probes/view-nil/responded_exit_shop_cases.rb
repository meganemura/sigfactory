# frozen_string_literal: true

# The two exits have already sent a response. A return between two
# successful loads still renders with a saved record.
SHOP = {
  "write" => {
    "app/controllers/replies_controller.rb" => <<~RUBY
      class RepliesController < ActionController::Base
        def show
          if params[:blank]
            redirect_to "/"
            return
          end
          @order = Order.find(1)
        end
        def edit
          head(:ok) and return if params[:blank]
          @order = Order.find(1)
        end
        def index
          @order = Order.find(1)
          return unless params[:replacement]
          @order = Order.find(2)
        end
        def new
          @order = Order.new
        end
      end
    RUBY
  }.merge(%w[show edit index new].to_h { |action| ["app/views/replies/#{action}.html.erb", "<%= @order.created_at.iso8601 %>\n"] })
}.freeze
CASES = %w[show edit].map do |action|
  ["Respond before returning from #{action}", nil, "nil", "RepliesController##{action}"]
end.freeze
