# frozen_string_literal: true

# The types of Turning never settle: what each round gives its variables, the
# next one changes. The rounds end at a number there and take the types that
# still move away. The other types of the project were read while those stood,
# and while Left's own cycle still waited, so the rounds go on without the
# types that moved until the rest settles.

READERS_OF = lambda do |one|
  names = [one, "#{one}_b", "#{one}_c"]
  <<~RUBY.gsub(/^/, "  ")
    #{names.map { "def seen_#{_1} = @#{_1}" }.join("\n")}
    def mid_#{one} = seen_#{one}
    def mid_#{one}_b = keep_#{one}(seen_#{one}_b)
    def mid_#{one}_c = seen_#{one}_c
    def deep_#{one} = mid_#{one}
    def deep_#{one}_b = mid_#{one}_b
    def deep_#{one}_c = [mid_#{one}_c].first
    private def keep_#{one}(one) = one
  RUBY
end

TURNING = <<~RUBY
  class Turning
    def one = @turn = [1]
    def two = @turn_c = keep_turn(@turn_b)
    def three = @turn_b = @turn&.to_s
    def four = @turn_b = @turn_b
    def five = @turn = @turn_c
    def six = @turn_c = @turn
  #{READERS_OF.("turn")}end
RUBY

LEFT = <<~RUBY
  class Left
    def one = @left = @left_c
    def two = @left = nil
    def three = @left_b = { k: @left_c }[:k]
    def four = @left_c = (@left ? @left_b : 1)
    def plain = @plain = :a
    def plainly = @plain
  #{READERS_OF.("left")}end
RUBY

CASES = [
  ["a write that waits beside types that never settle", TURNING + LEFT, "Left.new.tap(&:four).tap(&:one).seen_left", "Left#seen_left"],
  ["a type of its own beside types that never settle", TURNING + LEFT, "Left.new.tap(&:plain).plainly", "Left#plainly"],
  ["a type that never settles", TURNING + LEFT, "Turning.new.tap(&:one).seen_turn", "Turning#seen_turn"]
].freeze
