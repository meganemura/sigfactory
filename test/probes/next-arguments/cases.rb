# frozen_string_literal: true

# A write elsewhere does not affect the next read. A call that runs
# between the two can change the argument.
CASES = {
  "next statement" => "take @value",
  "another call" => "replace(Other.new); take @value",
  "receiver runs first" => "reset.take @value",
  "direct argument" => "take(factory)"
}.map do |name, body|
  source = <<~RUBY
    class Item
      def cost = 1
    end
    class Other
      def cost = "changed"
    end
    class Q
      def replace(x) = @value = x
      def factory = Item.new
      def reset
        replace(Other.new)
        self
      end
      def get
        @value = factory
        #{body}
      end
      #{body.start_with?("reset.") ? "protected" : "private"} def take(item)
        item.cost
      end
    end
  RUBY
  [name, source, "Q.new.get"]
end.freeze
