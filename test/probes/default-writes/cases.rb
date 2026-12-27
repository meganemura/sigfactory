# frozen_string_literal: true

# Default expressions run on the current receiver when the argument is omitted.
BODIES = [
  "def fill(x = (%s)) = x",
  "def fill(x: (%s)) = x",
  "def fill(x = (%s)); end",
  "def fill(x: (%s)); end",
  "def fill = proc { |x = (%s)| x }.call",
  "def fill = proc { |x: (%s)| x }.call",
  "def fill = ->(x = (%s)) { x }.call",
  "def fill = ->(x: (%s)) { x }.call"
].freeze
CASES = BODIES.product(["@tone = 1", "@tone &&= 2", "instance_variable_set(:@tone, 3)", "@other = 4"]).map.with_index do |(body, write), i|
  source = <<~RUBY
    class Box
      def initialize = @tone = "red"
      #{format(body, write)}
      def tone = @tone
    end
  RUBY
  ["default #{i} #{write}", source, "b = Box.new; b.fill; b.tone", "::Box#tone"]
end.freeze
