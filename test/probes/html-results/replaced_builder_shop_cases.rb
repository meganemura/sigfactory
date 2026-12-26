# A booted app that puts its own methods under what an element and
# content_tag call on the builder, with code that runs after the boot.
# [name, nil, run-time value, target]
BUFFER = "Instance[%w[ActiveSupport::SafeBuffer String Comparable Object]]"
SHOP = { "write" => {
  "app/helpers/money_helper.rb" => <<~RUBY,
    module MoneyHelper
      def amount(cents) = format("%d cents", cents)
      def element = tag.div("Paid")
      def void = tag.br
      def named = tag("br")
      def content = content_tag(:p, "Paid")
    end
  RUBY
  "app/models/late_elements.rb" => <<~RUBY
    module LateElements
      def self.install
        ActionView::Helpers::TagHelper::TagBuilder.class_eval do
          private def tag_string(*, **) = 7
          def content_tag_string(*) = 7
        end
      end
    end
  RUBY
} }.freeze
CASES = [
  ["HG an element whose tag_string is the app's", nil, "7", "MoneyHelper#element"],
  ["HG a void element, which calls another", nil, BUFFER, "MoneyHelper#void"],
  ["HG tag with a name, control", nil, BUFFER, "MoneyHelper#named"],
  ["HG content_tag, whose content_tag_string is the app's", nil, "7", "MoneyHelper#content"]
].freeze
