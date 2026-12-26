# A booted app whose class hands `tag` on to a view, as a presenter does:
# the line makes a method of that class and takes no type from the views.
# [name, nil, run-time value, target]
BUFFER = "Instance[%w[ActiveSupport::SafeBuffer String Comparable Object]]"
BUILDER = "Instance[%w[ActionView::Helpers::TagHelper::TagBuilder Object]]"
SHOP = { "write" => {
  "app/helpers/money_helper.rb" => <<~RUBY,
    module MoneyHelper
      def amount(cents) = format("%d cents", cents)
      def bare = tag
      def element = tag.div("Paid")
      def named = tag("br")
    end
  RUBY
  "app/models/order_card.rb" => <<~RUBY
    class OrderCard
      delegate :tag, :link_to, to: :context
      attr_reader :context

      def initialize(context)
        @context = context
      end

      def row = tag.div("Paid")
    end
  RUBY
} }.freeze
CASES = [
  ["HD an element in a helper", nil, BUFFER, "MoneyHelper#element"],
  ["HD tag of a name in a helper", nil, BUFFER, "MoneyHelper#named"],
  ["HD tag with no name in a helper", nil, BUILDER, "MoneyHelper#bare"],
  ["HD an element in the class that hands tag on", nil, BUFFER, "OrderCard#row"]
].freeze
