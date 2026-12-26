# A booted app that builds HTML with `tag`: its elements, the builder kept
# in a local, a name that only method_missing answers, and the ways to give
# `tag` a name that the text does not show. Each value is what the shop's
# own Rails gave.
# [name, nil, run-time value, target]
BUFFER = "Instance[%w[ActiveSupport::SafeBuffer String Comparable Object]]"
BUILDER = "Instance[%w[ActionView::Helpers::TagHelper::TagBuilder Object]]"
SHOP = { "write" => {
  "app/helpers/money_helper.rb" => <<~RUBY
    module MoneyHelper
      def amount(cents) = format("%d cents", cents)
      def content = tag.div("Paid", class: "note")
      def block = tag.div { "Paid" }
      def block_of_nil = tag.div { nil }
      def void = tag.br
      def void_with_block = tag.hr { 7 }
      def closed = tag.circle(r: 1)
      def open = tag.circle { "Paid" }
      def nested = tag.ul(class: "row") { |t| t.li("Paid") }
      def titled = tag.title("Paid")
      def spread(rows) = tag.div(*rows)
      def keyed = tag.div("Paid", "data-id" => 1)
      def both = tag.div("a") + tag.br
      def in_a_local
        builder = tag
        builder.span("Paid")
      end
      def card = tag.order_card("Paid")
      def card_in_a_local
        builder = tag
        builder.order_card("Paid")
      end
      def attributes = tag.attributes(id: "a")
      def named_nil = tag(nil)
      def splat_name(names = ["br"]) = tag(*names)
      def splat_nothing(names = []) = tag(*names)
      def double_splat(options = {}) = tag(**options)
      def sent = tag.public_send(:div, "Paid")
      def nil_name(name = nil) = tag(name)
      def either(plain) = plain ? tag : tag("br")
    end
  RUBY
} }.freeze
CASES = [
  *%w[content block block_of_nil void void_with_block closed open nested titled spread keyed both in_a_local card card_in_a_local attributes splat_name sent].map { ["HE #{_1}", nil, BUFFER, "MoneyHelper##{_1}"] },
  *%w[named_nil splat_nothing double_splat nil_name either].map { ["HE #{_1}, the builder", nil, BUILDER, "MoneyHelper##{_1}"] },
  ["HE either, the other branch", nil, BUFFER, "MoneyHelper#either"]
].freeze
