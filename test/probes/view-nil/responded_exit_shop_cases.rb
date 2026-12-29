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
        def observed
          head :ok if params[:blank]
          return if performed?
          @order = Order.find(1)
        end
        def sent
          return send("head", :ok) if params[:blank]
          @order = Order.find(1)
        end
        def either
          if params[:blank]
            unless params[:allowed]
              head :ok
            else
              head :gone
            end
            return
          end
          @order = Order.find(1)
        end
        def combined
          @order = Order.new
          return head(:ok) && true if params[:blank]
          @order = Order.find(1)
        end
        def tapped
          @order = Order.new
          return head(:ok).tap { } if params[:blank]
          @order = Order.find(1)
        end
        def bound
          @order = Order.new
          return self.method(:head).call(:ok) if params[:blank]
          @order = Order.find(1)
        end
        def impossible
          @order = Order.new
          return if nil
          @order = Order.find(1)
        end
        def fallback
          @order = Order.new
          return (head(:ok) || head(:gone)) if params[:blank]
          @order = Order.find(1)
        end
        def confirmed
          @order = Order.new
          head :ok if params[:blank]
          performed? and return
          @order = Order.find(1)
        end
        def conjunction
          @order = Order.new
          head :ok if params[:blank]
          return if performed? && params[:blank]
          @order = Order.find(1)
        end
        def inverted
          @order = Order.new
          head :ok if params[:blank]
          return unless !performed?
          @order = Order.find(1)
        end
        def public_call
          @order = Order.new
          return public_method(:head).call(:ok) if params[:blank]
          @order = Order.find(1)
        end
        def array
          @order = Order.new
          return [head(:ok)] if params[:blank]
          @order = Order.find(1)
        end
        def present
          @order = Order.new
          head :ok if params[:blank]
          return if performed?.present?
          @order = Order.find(1)
        end
        def blank
          @order = Order.new
          head :ok if params[:blank]
          return unless performed?.blank?
          @order = Order.find(1)
        end
        def wrapped
          @order = Order.new
          return {done: head(:ok)} if params[:blank]
          @order = Order.find(1)
        end
        def grouped
          @order = Order.new
          return (begin; head :ok; end) if params[:blank]
          @order = Order.find(1)
        end
        def multi
          @order = Order.new
          return 1, (self).head(:ok) if params[:blank]
          @order = Order.find(1)
        end
        def rescued
          @order = Order.new
          return (head(:ok) rescue head(:gone)) if params[:blank]
          @order = Order.find(1)
        end
        def compare
          @order = Order.new
          head :ok if params[:blank]
          return if performed? == true
          @order = Order.find(1)
        end
        def callable
          @order = Order.new
          return method(:head).to_proc.call(:ok) if params[:blank]
          @order = Order.find(1)
        end
        def choice
          @order = Order.new
          return case params[:blank]; when "1"; head :ok; else; head :gone; end if params[:blank]
          @order = Order.find(1)
        end
        def required
          @order = Order.new
          return false || head(:ok) if params[:blank]
          @order = Order.find(1)
        end
        def new
          @order = Order.new
        end
      end
    RUBY
  }.merge(%w[show edit index new observed sent either combined tapped bound impossible fallback confirmed conjunction inverted public_call array present blank wrapped grouped multi rescued compare callable choice required].to_h { |action| ["app/views/replies/#{action}.html.erb", "<%= @order.created_at.iso8601 %>\n"] })
}.freeze
CASES = %w[show edit observed either].map do |action|
  ["Respond before returning from #{action}", nil, "nil", "RepliesController##{action}"]
end.freeze
