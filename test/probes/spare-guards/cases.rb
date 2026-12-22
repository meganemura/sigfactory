# The checkers add nil to the value of every call with `&.`. A def that ends
# with one is typed where the type before the guard has a nil, and only there.
# [name, source, expression, target]
SPARE = <<~RUBY
  class Q
    def initialize = @n = 1

    def name = "a"

    def maybe = @n > 1 ? "a" : nil

    def up = name&.upcase

    def up_maybe = maybe&.upcase

    def both = [name&.upcase, 1]
  end
RUBY
CASES = [
  ["a guard on a value that is never nil", SPARE, "Q.new.up", "Q#up"],
  ["a guard on a value that may be nil", SPARE, "Q.new.up_maybe", "Q#up_maybe"],
  ["a guard inside another value", SPARE, "Q.new.both", "Q#both"]
].freeze
