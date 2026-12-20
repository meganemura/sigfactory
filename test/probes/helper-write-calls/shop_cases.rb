# A view's instance variable stays untyped where a helper writes it on the
# view. With SIGFACTORY_HELPER_WRITE_CALLS a helper's write counts only on
# the views where some call can run the writing method. A call in this
# view's template, directly or through another helper, a call with a
# computed name, and a template that names the method in a symbol must
# keep the variable untyped: the template then reads the helper's nil.
# [name, nil, run-time value, target]
ORDER = %w[Order ApplicationRecord ActiveRecord::Base Object BasicObject].freeze
CLERK = <<~RUBY
  class %<name>s < ActionController::Base
    before_action :find_order

    def show
    end

    private

    def find_order
      @order = Order.find(1)
    end
  end
RUBY
SHOP = {
  "write" => {
    "app/helpers/order_stamp_helper.rb" => <<~RUBY,
      module OrderStampHelper
        def as_clerk(order)
          @order = order
          yield
          @order = nil
        end

        def stamped(order, &block) = as_clerk(order, &block)
      end
    RUBY
    "app/controllers/quiet_orders_controller.rb" => format(CLERK, name: "QuietOrdersController"),
    "app/controllers/stamp_orders_controller.rb" => format(CLERK, name: "StampOrdersController"),
    "app/controllers/chain_orders_controller.rb" => format(CLERK, name: "ChainOrdersController"),
    "app/controllers/sent_orders_controller.rb" => format(CLERK, name: "SentOrdersController"),
    "app/controllers/other_orders_controller.rb" => format(CLERK, name: "OtherOrdersController"),
    "app/views/quiet_orders/show.html.erb" => "<%= @order.number %>\n",
    "app/views/stamp_orders/show.html.erb" => "<% as_clerk(nil) { } %><%= @order.inspect %>\n",
    "app/views/chain_orders/show.html.erb" => "<% stamped(nil) { } %><%= @order.inspect %>\n",
    "app/views/sent_orders/show.html.erb" => "<% send([\"as\", \"clerk\"].join(\"_\"), nil) { } %><%= @order.inspect %>\n",
    "app/views/other_orders/show.html.erb" => "<% stamped(Order.find(1)) { } %><%= @order.number %>\n"
  }
}.freeze
CASES = [
  ["HW1 only another view runs the helper", nil, "Instance[#{ORDER.inspect}]", "Sigfactory::Views::QuietOrdersController@order"],
  ["HW2 this view's template calls the helper", nil, "nil", "Sigfactory::Views::StampOrdersController@order"],
  ["HW3 this view calls it through another helper", nil, "nil", "Sigfactory::Views::ChainOrdersController@order"],
  ["HW4 a send with a computed name", nil, "nil", "Sigfactory::Views::SentOrdersController@order"]
].freeze
