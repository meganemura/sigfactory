# A booted app that answers a name which Action View's helpers call on the
# view: a helper of the app, which the booted app shows, and a module that
# code mixes in after the boot, which only the text shows.
# [name, nil, run-time value, target]
BUFFER = "Instance[%w[ActiveSupport::SafeBuffer String Comparable Object]]"
SHOP = { "write" => {
  "app/helpers/money_helper.rb" => <<~RUBY,
    module MoneyHelper
      def amount(cents) = format("%d cents", cents)
      def content_tag(*) = nil
      def order_row = link_to("Order", "/orders")
      def pay = button_to("Pay", "/orders")
      def logo = image_tag("/logo.png")
      def line_break = "<br>".html_safe
    end
  RUBY
  "app/models/late_tags.rb" => <<~RUBY
    module LateTags
      def tag(*) = 7
      def self.install = ActionView::Base.include(LateTags)
    end
  RUBY
} }.freeze
CASES = [
  ["HA link_to where the app answers content_tag", nil, "nil", "MoneyHelper#order_row"],
  ["HA button_to where the app answers content_tag", nil, "nil", "MoneyHelper#pay"],
  ["HA image_tag where a module mixed in late answers tag", nil, "7", "MoneyHelper#logo"],
  ["HA html_safe, which none of them reaches, control", nil, BUFFER, "MoneyHelper#line_break"]
].freeze
