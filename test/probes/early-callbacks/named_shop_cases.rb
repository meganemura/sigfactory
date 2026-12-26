# The ways other than a callback of its own by which Rails runs a public
# method before a later callback writes the variable.
# [name, expression, run-time value, target]
controller = ->(name, body) { "class #{name}Controller < ActionController::Base\n#{body.gsub(/^(?=.)/, "  ")}end\n" }
SHOP = {
  "write" => {
    "app/controllers/asks_controller.rb" => controller.("Asks", <<~B),
      before_action :pass, if: :copy
      before_action :load
      def show = head(:ok)
      def copy = (@copied = @given; false)
      def pass = nil
      def load = @given = 7
      def copied = @copied
    B
    "app/controllers/arounds_controller.rb" => controller.("Arounds", <<~B),
      around_action :copy
      before_action :load
      def show = head(:ok)
      def copy
        @copied = @given
        yield
      end
      def load = @given = 7
      def copied = @copied
    B
    "app/controllers/rescues_controller.rb" => controller.("Rescues", <<~B),
      rescue_from ArgumentError, with: :copy
      before_action :fail_first
      before_action :load
      def show = head(:ok)
      def fail_first = raise(ArgumentError, "x")
      def copy
        @copied = @given
        head :ok
      end
      def load = @given = 7
      def copied = @copied
    B
    "app/controllers/calls_controller.rb" => controller.("Calls", <<~B),
      before_action :load
      def show = head(:ok)
      def copy = @copied = @given
      def copied = @copied

      private

      def load
        copy
        @given = 7
      end
    B
    "app/controllers/actions_controller.rb" => controller.("Actions", <<~B)
      before_action :load, except: []
      after_action :copy
      def show
        copy
        head :ok
      end
      def copy = @copied = @given
      def load = @given = 7
      def copied = @copied
    B
  }
}.freeze
run = ->(name) { "c = #{name}Controller.new; c.dispatch(:show, ActionDispatch::Request.new(Rack::MockRequest.env_for(\"/\")), ActionDispatch::Response.new); c.copied" }
CASES = [
  ["A condition of an earlier callback", run.("Asks"), "nil", "AsksController#copied"],
  ["An around callback", run.("Arounds"), "nil", "AroundsController#copied"],
  ["A method that rescue_from names", run.("Rescues"), "nil", "RescuesController#copied"],
  ["A call in the callback that writes, before the write", run.("Calls"), "nil", "CallsController#copied"],
  ["A call in an action and a callback after it", run.("Actions"), "7", "ActionsController#copied"]
].freeze
