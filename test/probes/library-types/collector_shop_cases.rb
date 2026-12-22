# The type of respond_to's block where the app does nothing to it, beside
# code that looks like what takes it away: a class of the same name in a
# module of the app, a remove_const of another name, and a send of a
# computed name to a relation in a test.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/services/billing.rb" => <<~RUBY,
      module Billing
        Rates = Struct.new(:rows)
        Collector = Struct.new(:rows)

        def self.reset = send(:remove_const, :Rates)
      end
    RUBY
    "test/models/order_sort_test.rb" => <<~RUBY,
      class OrderSortTest < ActiveSupport::TestCase
        def sorted(way) = Order.all.public_send(way)
      end
    RUBY
    "app/controllers/formats_controller.rb" => <<~RUBY
      class FormatsController < ActionController::Base
        def show
          respond_to do |format|
            picked(format)
            format.html { head :ok }
          end
        end

        private

        def picked(format) = format
      end
    RUBY
  }
}.freeze
CASES = [
  ["the block of respond_to", nil, "Instance[%w[ActionController::MimeResponds::Collector AbstractController::Collector Object]]", "FormatsController#picked"]
].freeze
