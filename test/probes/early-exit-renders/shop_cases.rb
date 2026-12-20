# A template's instance variable takes its controller's type when a
# before_action writes it on every path. With SIGFACTORY_EARLY_EXIT_RENDERS
# the callback's def may be one a concern holds, read at the place the
# booted app names for the method. A conditional write, and a later
# concern whose def of the name writes nothing, must keep the variable
# untyped: the template then reads nil.
# [name, nil, run-time value, target]
ORDER = %w[Order ApplicationRecord ActiveRecord::Base Object BasicObject].freeze
SHOP = {
  "write" => {
    "app/controllers/concerns/order_scoped.rb" => <<~RUBY,
      module OrderScoped
        extend ActiveSupport::Concern

        included do
          before_action :find_order
        end

        private

        def find_order
          @order = Order.find(1)
        end
      end
    RUBY
    "app/controllers/concerns/maybe_order.rb" => <<~RUBY,
      module MaybeOrder
        extend ActiveSupport::Concern

        included do
          before_action :find_order
        end

        private

        def find_order
          @order = Order.find(1) if params[:order_id]
        end
      end
    RUBY
    "app/controllers/concerns/no_order.rb" => <<~RUBY,
      module NoOrder
        private

        def find_order
        end
      end
    RUBY
    "app/controllers/scoped_orders_controller.rb" => <<~RUBY,
      class ScopedOrdersController < ActionController::Base
        include OrderScoped

        def show
        end
      end
    RUBY
    "app/controllers/maybe_orders_controller.rb" => <<~RUBY,
      class MaybeOrdersController < ActionController::Base
        include MaybeOrder

        def show
        end
      end
    RUBY
    "app/controllers/replaced_orders_controller.rb" => <<~RUBY,
      class ReplacedOrdersController < ActionController::Base
        include OrderScoped
        include NoOrder

        def show
        end
      end
    RUBY
    "app/views/scoped_orders/show.html.erb" => "<%= @order.number %>\n",
    "app/views/maybe_orders/show.html.erb" => "<%= @order.number %>\n",
    "app/views/replaced_orders/show.html.erb" => "<%= @order.number %>\n"
  }
}.freeze
CASES = [
  ["EE1 a concern's before_action writes it", nil, "Instance[#{ORDER.inspect}]", "Sigfactory::Views::ScopedOrdersController@order"],
  ["EE2 a concern's before_action may not write it", nil, "nil", "Sigfactory::Views::MaybeOrdersController@order"],
  ["EE3 a later concern's def writes nothing", nil, "nil", "Sigfactory::Views::ReplacedOrdersController@order"]
].freeze
