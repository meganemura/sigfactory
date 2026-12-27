# frozen_string_literal: true

CASES = ["include Container", "prepend Container", "self.prepend ::Container", "prepend Container if true"].product(
  ["items", "items.first", "items.last", "items.size", "items.map(&:to_s)"]
).map do |mix, body|
  code = <<~RUBY
    module Container
      def items = [1]
    end
    class Box
      #{mix}
      def use = #{body}
    end
  RUBY
  ["#{mix} #{body}", code, "Box.new.use", "Box#use"]
end.freeze
