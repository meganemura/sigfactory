# A callback that is a public method reads a variable that a later callback
# writes: Rails runs it before the write, so the value is nil.
# [name, expression, run-time value, target]
base = "class %sController < ActionController::Base\n%s\nend\n"
SHOP = {
  "write" => {
    "app/controllers/copies_controller.rb" => base % ["Copies", <<~B.gsub(/^(?=.)/, "  ").chomp],
      before_action :copy
      before_action :load
      def show = head(:ok)
      def copy = @copied = @given
      def load = @given = 7
      def copied = @copied
    B
    "app/controllers/orders_controller.rb" => base % ["Orders", <<~B.gsub(/^(?=.)/, "  ").chomp],
      before_action :load
      before_action :copy
      def show = head(:ok)
      def copy = @copied = @given
      def load = @given = 7
      def copied = @copied
    B
    "app/controllers/skips_controller.rb" => base % ["Skips", <<~B.gsub(/^(?=.)/, "  ").chomp],
      before_action :load, only: :show
      before_action :copy
      def show = head(:ok)
      def index = head(:ok)
      def copy = @copied = @given
      def load = @given = 7
      def copied = @copied
    B
    "app/controllers/hides_controller.rb" => base % ["Hides", <<~B.gsub(/^(?=.)/, "  ").chomp]
      before_action :copy
      before_action :load
      def show = head(:ok)
      def copied = @copied

      private

      def copy = @copied = @given
      def load = @given = 7
    B
  }
}.freeze
run = ->(name, action) { "c = #{name}Controller.new; c.dispatch(:#{action}, ActionDispatch::Request.new(Rack::MockRequest.env_for(\"/\")), ActionDispatch::Response.new); c.copied" }
CASES = [
  ["A public callback that runs before the write", run.("Copies", "show"), "nil", "CopiesController#copied"],
  ["A public callback that runs after the write", run.("Orders", "show"), "7", "OrdersController#copied"],
  ["A public callback after a write of one action", run.("Skips", "index"), "nil", "SkipsController#copied"],
  ["A private callback that runs before the write", run.("Hides", "show"), "nil", "HidesController#copied"]
].freeze
