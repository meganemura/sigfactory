# A way past the premises of the type of respond_to's block: remove_const
# leaves the name to the next one Ruby finds from the body of respond_to,
# which is a class of the app at the top. The file holds no other way, since
# each of them takes the type away in the whole shop.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/services/collector.rb" => <<~RUBY,
      class Collector
        def initialize(*) = @blocks = {}

        def html(&block) = @blocks[:html] = block

        def negotiate_format(request) = @format = Mime[:html]

        def any_response? = false

        def response = @blocks[:html]
      end
    RUBY
    "app/controllers/swaps_controller.rb" => <<~RUBY
      class SwapsController < ActionController::Base
        def show
          swap
          respond_to do |format|
            picked(format)
            format.html { head :ok }
          end
        end

        private

        def picked(format) = format

        def swap = ActionController::MimeResponds.send(:remove_const, :Collector)
      end
    RUBY
  }
}.freeze
CASES = [
  ["the block of respond_to after remove_const", nil, "Instance[%w[Collector Object]]", "SwapsController#picked"]
].freeze
