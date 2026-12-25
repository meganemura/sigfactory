# frozen_string_literal: true

# The types of Turning never settle. What the rounds read from the bodies of
# the libraries has no part in that, so it stays once Turning's own types are
# taken away.
SHOP = {
  "write" => {
    "app/models/turning.rb" => <<~RUBY,
      class Turning
        def one = @turn = [1]
        def two = @turn_c = keep_turn(@turn_b)
        def three = @turn_b = @turn&.to_s
        def four = @turn_b = @turn_b
        def five = @turn = @turn_c
        def six = @turn_c = @turn
        def seen_turn = @turn
        def seen_turn_c = @turn_c

        private def keep_turn(one) = one
      end
    RUBY
    "app/models/naming.rb" => <<~RUBY
      class Naming
        def slug = "A b".parameterize
      end
    RUBY
  }
}.freeze
CASES = [
  ["a library's method beside types that never settle", nil, "\"a-b\"", "Naming#slug"],
  ["a type that never settles", nil, "[1]", "Turning#seen_turn"]
].freeze
