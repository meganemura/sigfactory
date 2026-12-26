# A booted app whose helper hands `tag` on to another object, and another
# whose class does so and is no view.
# [name, nil, run-time value, target]
SHOP = { "write" => {
  "app/helpers/money_helper.rb" => <<~RUBY,
    module MoneyHelper
      def amount(cents) = format("%d cents", cents)
      def bare = tag
      def element = tag.div("Paid")
      def named = tag("br")
      def logo = image_tag("/logo.png")
    end
  RUBY
  "app/helpers/sheet_helper.rb" => <<~RUBY,
    module SheetHelper
      delegate :tag, to: :sheet
      def sheet = Sheet.new
    end
  RUBY
  "app/models/sheet.rb" => <<~RUBY
    class Sheet
      def tag(*) = Struct.new(:text) { def div(*) = text }.new(7)
    end
  RUBY
} }.freeze
CASES = [
  ["HH the element of what a helper hands tag to", nil, "7", "MoneyHelper#element"],
  ["HH tag of a name, from there", nil, "Instance[%w[Struct Object]]", "MoneyHelper#named"],
  ["HH tag with no name, from there", nil, "Instance[%w[Struct Object]]", "MoneyHelper#bare"],
  ["HH image_tag, which calls tag on the view", nil, "Instance[%w[Struct Object]]", "MoneyHelper#logo"]
].freeze
