# frozen_string_literal: true

# Built-in collection `map` / `filter_map` keeps block return values inside the
# returned Array until that Array leaves the app. Using `cast` (a method name
# that gems in shop's bundle invoke) and `@kept = word` ensures origin/main
# leaves the parameter untyped while this rule types it as String.
SHOP = {
  "write" => {
    "app/models/bm_array_price.rb" => <<~RUBY,
      class BmArrayPrice
        def self.items = %w[egg tea].map { |name| new(name) }
        def initialize(name) = @name = name
        def cast(word) = @kept = word
      end
      class BmArrayCaller
        def run
          BmArrayPrice.items.each { |p| p.cast("egg") }
          nil
        end
      end
    RUBY
    "app/models/bm_chain_price.rb" => <<~RUBY,
      class BmChainPrice
        def self.items(entries) = Array(entries).filter_map { |entry| pick(entry) }.map { |made| new(**made) }.freeze
        def self.pick(entry) = { name: entry }
        def initialize(name:) = @name = name
        def cast(word) = @kept = word
      end
      class BmChainCaller
        def run
          BmChainPrice.items(["egg"]).each { |p| p.cast("egg") }
          nil
        end
      end
    RUBY
    "app/models/bm_frozen_price.rb" => <<~RUBY,
      class BmFrozenPrice
        BM_KINDS = %w[egg tea].freeze
        def self.items = BM_KINDS.map { |name| new(name) }
        def initialize(name) = @name = name
        def cast(word) = @kept = word
      end
      class BmFrozenCaller
        def run
          BmFrozenPrice.items.each { |p| p.cast("egg") }
          nil
        end
      end
    RUBY
    "app/models/bm_escaped_price.rb" => <<~RUBY,
      class BmEscapedPrice
        def self.items = %w[egg tea].map { |name| new(name) }
        def initialize(name) = @name = name
        def cast(word) = @kept = word
      end
      class BmEscapedCaller
        def run = Rails.cache.write("bm_escaped", BmEscapedPrice.items)
      end
    RUBY
    "app/models/bm_block_escape_price.rb" => <<~RUBY,
      class BmBlockEscapePrice
        def self.items = %w[egg tea].map { |name| new(name).tap { |p| Rails.cache.write("bm_block", p) } }
        def initialize(name) = @name = name
        def cast(word) = @kept = word
      end
      class BmBlockEscapeCaller
        def run
          BmBlockEscapePrice.items.each { |p| p.cast("egg") }
          nil
        end
      end
    RUBY
    "app/models/bm_unfrozen_price.rb" => <<~RUBY,
      class BmUnfrozenPrice
        BM_OPEN_KINDS = %w[egg tea]
        def self.items = BM_OPEN_KINDS.map { |name| new(name) }
        def initialize(name) = @name = name
        def cast(word) = @kept = word
      end
      class BmUnfrozenCaller
        def run
          BmUnfrozenPrice.items.each { |p| p.cast("egg") }
          nil
        end
      end
    RUBY
  }
}.freeze

CASES = [
  ["BM0 array map stays local", nil, "\"egg\"", "BmArrayPrice#cast(word)"],
  ["BM1 Array(x).filter_map.map.freeze stays local", nil, "\"egg\"", "BmChainPrice#cast(word)"],
  ["BM2 frozen constant array map stays local", nil, "\"egg\"", "BmFrozenPrice#cast(word)"],
  ["BM3 escaped array widens", nil, "1", "BmEscapedPrice#cast(word)"],
  ["BM4 block escape widens", nil, "1", "BmBlockEscapePrice#cast(word)"],
  ["BM5 unfrozen constant array stays open", nil, "1", "BmUnfrozenPrice#cast(word)"]
].freeze
