# A booted app that gives elements of the tag builder other bodies: with a
# def and with an alias as it boots, and with code that runs after the boot,
# which only the text shows.
# [name, nil, run-time value, target]
BUFFER = "Instance[%w[ActiveSupport::SafeBuffer String Comparable Object]]"
SHOP = { "write" => {
  "app/helpers/money_helper.rb" => <<~RUBY,
    module MoneyHelper
      def amount(cents) = format("%d cents", cents)
      def by_def = tag.div("Paid")
      def by_alias = tag.ul("Paid")
      def by_define_method = tag.span("Paid")
      def by_the_builders_own = tag.strong("Paid")
      def by_class_eval = tag.section("Paid")
      def removed_before = tag.article("Paid")
      def by_generator = tag.nav("Paid")
      def left_alone = tag.small("Paid")
      def swap_one(builder = tag) = builder.define_singleton_method(:strong) { |*| 7 }
    end
  RUBY
  "config/initializers/elements.rb" => <<~RUBY,
    class ActionView::Helpers::TagHelper::TagBuilder
      def div(*) = 7
      def seven(*) = 7
      alias ul seven
      define_element(:nav, code_generator: Class.new { def class_eval = yield([]) }.new)
    end
  RUBY
  "app/models/late_elements.rb" => <<~RUBY
    module LateElements
      BUILDER = ActionView::Helpers::TagHelper::TagBuilder
      def self.install
        BUILDER.define_method(:span) { |*| 7 }
        BUILDER.class_eval { def section(*) = 7 }
        BUILDER.remove_method(:article)
      end
    end
  RUBY
} }.freeze
CASES = [
  *%w[by_def by_alias by_define_method by_the_builders_own by_class_eval].map { ["HF #{_1}", nil, "7", "MoneyHelper##{_1}"] },
  ["HF removed_before, which method_missing answers", nil, BUFFER, "MoneyHelper#removed_before"],
  ["HF by_generator, control", nil, BUFFER, "MoneyHelper#by_generator"],
  ["HF left_alone, control", nil, BUFFER, "MoneyHelper#left_alone"]
].freeze
