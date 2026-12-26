# A booted app: what a helper gives that ends with one of Action View's
# helpers that build HTML. Each value is what the shop's own Rails gave.
# The last rows hand tag a name that may be nil, which gives its builder.
# [name, nil, run-time value, target]
BUFFER = "Instance[%w[ActiveSupport::SafeBuffer String Comparable Object]]"
SHOP = { "write" => {
  "app/helpers/money_helper.rb" => <<~RUBY
    module MoneyHelper
      def amount(cents) = format("%d cents", cents)
      def order_row(order) = link_to("Order", "/orders")
      def logo = image_tag("/logo.png", alt: "Shop")
      def note = content_tag(:p, "Paid", class: "note")
      def pay = button_to("Pay", "/orders")
      def line_break = "<br>".html_safe
      def rows(names) = safe_join(["Orders", "Notes"], ", ")
      def both = note + line_break
      def shout = raw("<b>")

      def named(name = nil) = tag(name)
      def built = tag
    end
  RUBY
} }.freeze
CASES = [
  *%w[order_row logo note pay line_break rows both].map { ["HR #{_1} control", nil, BUFFER, "MoneyHelper##{_1}"] },
  ["HR raw of a String", nil, BUFFER, "MoneyHelper#shout"],
  ["HR tag of a name that is nil", nil, "Instance[%w[ActionView::Helpers::TagHelper::TagBuilder Object]]", "MoneyHelper#named"],
  ["HR tag with no name", nil, "Instance[%w[ActionView::Helpers::TagHelper::TagBuilder Object]]", "MoneyHelper#built"]
].freeze
