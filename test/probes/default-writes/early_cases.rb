# frozen_string_literal: true

# initialize can call a reader before the first statement of its body.
CASES = ["x = %s", "x: %s"].product(["tone", "self.tone", "1", "nil"]).map.with_index do |(param, value), i|
  source = <<~RUBY
    class Box
      def initialize(#{format(param, value)})
        @tone = "red"
        @early = x
      end
      def tone = @tone
      def early = @early
    end
  RUBY
  read = value.include?("tone")
  ["initialize #{i} #{value}", source, read ? "Box.new.early" : "Box.new.tone", "::Box#tone"]
end.freeze
