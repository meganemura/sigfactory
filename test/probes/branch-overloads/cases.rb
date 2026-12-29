# frozen_string_literal: true

# An unknown index may be a range. The result of the slice is then an
# array even when an overload for a single position comes first.
CASES = [
  ["an unknown arm beside a range", <<~APP, 'Shelf.new.slice(false, 0..0)', "Shelf#slice"]
    class Shelf
      def slice(flag, other) = ["a"][flag ? other : (0..0)]
    end
  APP
].freeze
