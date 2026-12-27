# frozen_string_literal: true

# A prepend on a descendant can change what an instance of the parent
# answers, but a prepend on an unrelated class cannot.
CASES = ["", " < Box"].product(["items", "items.first", "items.size", "items.last", "items.map(&:to_s)"]).map do |parent, read|
  code = <<~RUBY
    module Container
      def items = "tea"
    end
    class Box
      include Container
      def items = [1]
      def use = #{read}
    end
    class Other#{parent}
      prepend Container
      def items = [1]
    end
  RUBY
  ["Other#{parent} #{read}", code, "Box.new.use", "Box#use"]
end.freeze
