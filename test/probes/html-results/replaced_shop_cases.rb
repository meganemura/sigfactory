# A booted app that writes the variable content_tag keeps its builder in,
# and gives SafeBuffer a + of its own, which button_to ends with.
# [name, nil, run-time value, target]
BUFFER = "Instance[%w[ActiveSupport::SafeBuffer String Comparable Object]]"
SHOP = { "write" => {
  "app/helpers/money_helper.rb" => <<~RUBY,
    module MoneyHelper
      def amount(cents) = format("%d cents", cents)
      def swap_builder = @tag_builder = Struct.new(:text) { def content_tag_string(*) = text }.new(7)
      def note = content_tag(:p, "Paid")
      def order_row = link_to("Order", "/orders")
      def both = "<br>".html_safe + "<br>"
      def logo = image_tag("/logo.png")
    end
  RUBY
  "config/initializers/buffers.rb" => <<~RUBY
    class ActiveSupport::SafeBuffer
      def +(_other) = 7
    end
  RUBY
} }.freeze
CASES = [
  ["HW content_tag after a write of its builder", nil, "7", "MoneyHelper#note"],
  ["HW link_to after a write of the builder", nil, "7", "MoneyHelper#order_row"],
  ["HW a + of the app's own", nil, "7", "MoneyHelper#both"],
  ["HW image_tag, which reads no builder, control", nil, BUFFER, "MoneyHelper#logo"]
].freeze
