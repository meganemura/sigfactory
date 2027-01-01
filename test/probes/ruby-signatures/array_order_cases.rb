# frozen_string_literal: true

# Array returns the element's comparison result unchanged, including
# after an equal prefix or another array comparison.
source = <<~'RUBY'
  class Key
    def <=>(other) = "different"
    def coerce(other) = [self, other]
  end
  class Shelf
    def first = [Key.new] <=> [1]
    def later = [1, Key.new] <=> [1, 2]
    def nested = [[Key.new]] <=> [[2]]
    def right = [1] <=> [Key.new]
    def scalar = 1 <=> 2
    def own = Key.new <=> 1
    def ordinary = [1] <=> [2]
    def words = ["abc"] <=> ["def"]
    def split = ["abc"] <=>
      ["def"]
    def symbols = [:a] <=> [:b]
    def nested_numbers = [[1]] <=> [[2]]
  end
RUBY
CASES = %w[first later nested right scalar own ordinary words split symbols nested_numbers].map { |name| [name, source, "Shelf.new.#{name}", "Shelf##{name}"] }.freeze
