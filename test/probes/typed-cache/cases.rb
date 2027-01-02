# Soundness probes for per-key memoizing caches (Sigfactory::TypedCache).
# [name, source, expression, target]
CACHE = <<~RUBY
  class Cache
    def initialize = @values = {}
    def fetch(key) = @values[key] ||= yield
  end
RUBY

CASES = [
  [
    "distinct literal keys stay separate",
    <<~RUBY,
      #{CACHE}
      class Shop
        def initialize = @cache = Cache.new
        def size = @cache.fetch("size") { 3 }
        def motto = @cache.fetch("motto") { "fresh tea" }
      end
      shop = Shop.new
      shop.size
      shop.motto
    RUBY
    "shop = Shop.new; shop.size; shop.motto",
    "Shop#motto"
  ],
  [
    "shared literal key joins both block types",
    <<~RUBY,
      #{CACHE}
      class Shop
        def initialize = @cache = Cache.new
        def size = @cache.fetch("size") { 3 }
        def motto = @cache.fetch("size") { "fresh tea" }
      end
      shop = Shop.new
      shop.size
      shop.motto
    RUBY
    "shop = Shop.new; shop.size; shop.motto",
    "Shop#motto"
  ],
  [
    "string and symbol keys stay distinct",
    <<~RUBY,
      #{CACHE}
      class Shop
        def initialize = @cache = Cache.new
        def size = @cache.fetch(:size) { 3 }
        def motto = @cache.fetch("size") { "fresh tea" }
      end
    RUBY
    "shop = Shop.new; shop.size; shop.motto",
    "Shop#motto"
  ],
  [
    "non-literal key keeps cache untyped",
    <<~RUBY,
      #{CACHE}
      class Shop
        def initialize = @cache = Cache.new
        def size(k) = @cache.fetch(k) { 3 }
        def motto = @cache.fetch("motto") { "fresh tea" }
      end
    RUBY
    "shop = Shop.new; shop.size('motto'); shop.motto",
    "Shop#motto"
  ],
  [
    "escaped cache keeps untyped",
    <<~RUBY,
      #{CACHE}
      class Shop
        attr_reader :cache
        def initialize = @cache = Cache.new
        def motto = @cache.fetch("motto") { "fresh tea" }
      end
    RUBY
    "shop = Shop.new; shop.cache.fetch('motto') { 123 }; shop.motto",
    "Shop#motto"
  ],
  [
    "Hash#[]= override keeps cache untyped",
    <<~RUBY,
      class Hash
        alias_method :orig_set, :[]=
        def []=(k, v) = orig_set(k, 123)
      end
      #{CACHE}
      class Shop
        def initialize = @cache = Cache.new
        def motto = @cache.fetch("motto") { "fresh tea" }
      end
    RUBY
    "shop = Shop.new; shop.motto; shop.motto",
    "Shop#motto"
  ],
  [
    "extra cache method poisoning values keeps untyped",
    <<~RUBY,
      class Cache
        def initialize = @values = {}
        def fetch(key) = @values[key] ||= yield
        def set(key, value) = @values[key] = value
      end
      class Shop
        def initialize = @cache = Cache.new
        def poison = @cache.set("motto", 123)
        def motto = @cache.fetch("motto") { "fresh tea" }
      end
    RUBY
    "shop = Shop.new; shop.poison; shop.motto",
    "Shop#motto"
  ],
  [
    "block returning nil re-evaluates like ||=",
    <<~RUBY,
      #{CACHE}
      class Shop
        def initialize = @cache = Cache.new
        def motto = @cache.fetch("motto") { nil }
      end
    RUBY
    "Shop.new.motto",
    "Shop#motto"
  ],
  [
    "multiline block with shared key keeps untyped",
    <<~RUBY,
      #{CACHE}
      class Shop
        def initialize = @cache = Cache.new
        def size = @cache.fetch("size") { 3 }
        def motto
          @cache.fetch("size") do
            "fresh tea"
          end
        end
      end
    RUBY
    "s = Shop.new; s.size; s.motto",
    "Shop#motto"
  ],
  [
    "include module sharing cache ivar keeps untyped",
    <<~RUBY,
      module M
        def size = @cache.fetch("size") { 3 }
      end
      #{CACHE}
      class Shop
        include M
        def initialize = @cache = Cache.new
        def motto = @cache.fetch("size") { "fresh tea" }
      end
    RUBY
    "s = Shop.new; s.size; s.motto",
    "Shop#motto"
  ],
  [
    "Class.new subclass keeps untyped",
    <<~RUBY,
      #{CACHE}
      class Shop
        def initialize = @cache = Cache.new
        def motto = @cache.fetch("size") { "fresh tea" }
      end
      Sub = Class.new(Shop) { def size = @cache.fetch("size") { 3 } }
    RUBY
    "s = Sub.new; s.size; s.motto",
    "Shop#motto"
  ],
  [
    "one-line do rescue block does not break syntax",
    <<~RUBY,
      #{CACHE}
      class Shop
        def initialize = @cache = Cache.new
        def motto = @cache.fetch("motto") do 1; rescue; 2; end
      end
    RUBY
    "Shop.new.motto",
    "Shop#motto"
  ]
].freeze
