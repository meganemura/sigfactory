# frozen_string_literal: true

# Built-in collection `map` keeps block return values inside the returned Array
# until that Array leaves the app. Counterexamples where the Array or a block
# value leaves the app must widen the parameter type instead of trusting String.
SHOP = {
  "write" => {
    "app/models/bm_array_price.rb" => <<~RUBY,
      class BmArrayPrice
        def self.all = %w[egg tea].map { |name| new(name) }
        def initialize(name) = @name = name
        def holds?(word) = @name == word
      end
      class BmArrayCaller
        def run = BmArrayPrice.all.each { |p| p.holds?("egg") }
      end
    RUBY
    "app/models/bm_escaped_price.rb" => <<~RUBY,
      class BmEscapedPrice
        def self.all = %w[egg tea].map { |name| new(name) }
        def initialize(name) = @name = name
        def holds?(word) = @name == word
      end
      class BmEscapedCaller
        def run
          BmEscapedPrice.all.each { |p| p.holds?("egg") }
          BmEscapedPrice.all.each { |p| p.holds?(1) }
        end
      end
    RUBY
    "app/models/bm_block_escape_price.rb" => <<~RUBY,
      class BmBlockEscapePrice
        def self.all = %w[egg tea].map { |name| new(name).tap { |p| p.holds?(1) } }
        def initialize(name) = @name = name
        def holds?(word) = @name == word
      end
      class BmBlockEscapeCaller
        def run = BmBlockEscapePrice.all.each { |p| p.holds?("egg") }
      end
    RUBY
    "app/models/bm_range_price.rb" => <<~RUBY,
      class BmRangePrice
        def self.all = (1..2).map { |n| new(n) }
        def initialize(n) = @n = n
        def holds?(word) = @n == word
      end
      class BmRangeCaller
        def run = BmRangePrice.all.each { |p| p.holds?("egg") }
      end
    RUBY
    "app/models/bm_nested_price.rb" => <<~RUBY,
      class BmNestedPrice
        def self.all = %w[egg tea].map { |name| [new(name)] }
        def initialize(name) = @name = name
        def holds?(word) = @name == word
      end
      class BmNestedCaller
        def run = BmNestedPrice.all.flatten.each { |p| p.holds?("egg") }
      end
    RUBY
  }
}.freeze

CASES = [
  ["BM0 array map stays local", nil, "\"egg\"", "BmArrayPrice#holds?(word)"],
  ["BM1 escaped array widens to Integer", nil, "1", "BmEscapedPrice#holds?(word)"],
  ["BM2 block escape widens to Integer", nil, "1", "BmBlockEscapePrice#holds?(word)"],
  ["BM3 range map stays local", nil, "\"egg\"", "BmRangePrice#holds?(word)"],
  ["BM4 nested array widens conservatively", nil, "\"egg\"", "BmNestedPrice#holds?(word)"]
].freeze
