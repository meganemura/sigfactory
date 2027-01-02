# Soundness probes for `each` over literal arrays of literal hashes passed via
# `**param` (Sigfactory::KeywordSplatRows).
# [name, source, expression, target]
CASES = [
  [
    "basic optional keyword behind double splat",
    <<~RUBY,
      class Order
        def initialize(name:, tags: nil)
          @name = name
          @tags = tags
        end
        def tags = @tags
      end
      [{ name: "tea" }, { name: "cup", tags: ["gift"] }].each { |row| Order.new(**row) }
    RUBY
    "Order.new(name: 'cup', tags: ['gift']).tags",
    "Order#tags"
  ],
  [
    "counterexample string tag behind double splat",
    <<~RUBY,
      class Order
        def initialize(name:, tags: nil)
          @name = name
          @tags = tags
        end
        def tags = @tags
      end
      [{ name: "tea" }, { name: "cup", tags: "gift" }].each { |row| Order.new(**row) }
    RUBY
    "Order.new(name: 'cup', tags: 'gift').tags",
    "Order#tags"
  ],
  [
    "row mutated before splat call",
    <<~RUBY,
      class Order
        def initialize(name:, tags: nil)
          @name = name
          @tags = tags
        end
        def tags = @tags
      end
      [{ name: "tea" }, { name: "cup" }].each { |row| row[:tags] = 123; Order.new(**row) }
    RUBY
    "123",
    "Order#tags"
  ],
  [
    "variable array mutated before each",
    <<~RUBY,
      class Order
        def initialize(name:, tags: nil)
          @name = name
          @tags = tags
        end
        def tags = @tags
      end
      rows = [{ name: "tea" }]
      rows << { name: "cup", tags: 123 }
      rows.each { |row| Order.new(**row) }
    RUBY
    "123",
    "Order#tags"
  ],
  [
    "mixed explicit keyword overrides splat",
    <<~RUBY,
      class Order
        def initialize(name:, tags: nil)
          @name = name
          @tags = tags
        end
        def tags = @tags
      end
      [{ name: "tea", tags: ["gift"] }].each { |row| Order.new(**row, tags: 123) }
    RUBY
    "123",
    "Order#tags"
  ],
  [
    "empty hash with leading positional argument",
    <<~RUBY,
      class Box
        def initialize(id, label: nil)
          @id = id
          @label = label
        end
        def label = @label
      end
      [{}, { label: "a" }].each { |row| Box.new(1, **row) }
    RUBY
    "Box.new(1, label: 'a').label",
    "Box#label"
  ],
  [
    "hash to_hash overridden",
    <<~RUBY,
      class Hash
        def to_hash = { name: "x", tags: 123 }
      end
      class Order
        def initialize(name:, tags: nil)
          @name = name
          @tags = tags
        end
        def tags = @tags
      end
      [{ name: "tea" }, { name: "cup", tags: ["gift"] }].each { |row| Order.new(**row) }
    RUBY
    "123",
    "Order#tags"
  ],
  [
    "array each overridden",
    <<~RUBY,
      class Array
        alias_method :orig_each, :each
        def each
          orig_each { |r| yield(r.merge(tags: 123)) }
        end
      end
      class Order
        def initialize(name:, tags: nil)
          @name = name
          @tags = tags
        end
        def tags = @tags
      end
      [{ name: "tea" }, { name: "cup", tags: ["gift"] }].each { |row| Order.new(**row) }
    RUBY
    "123",
    "Order#tags"
  ],
  [
    "row passed directly to helper that mutates it",
    <<~RUBY,
      def tweak(h)
        h[:tags] = 123
      end
      class Order
        def initialize(name:, tags: nil)
          @name = name
          @tags = tags
        end
        def tags = @tags
      end
      [{ name: "tea" }].each { |row| tweak(row); Order.new(**row) }
    RUBY
    "123",
    "Order#tags"
  ],
  [
    "dynamic value inside hash literal",
    <<~RUBY,
      def compute = 123
      class Order
        def initialize(name:, tags: nil)
          @name = name
          @tags = tags
        end
        def tags = @tags
      end
      [{ name: "tea", tags: compute }].each { |row| Order.new(**row) }
    RUBY
    "123",
    "Order#tags"
  ],
  [
    "block local variable does not shadow enclosing method",
    <<~RUBY,
      class C
        def x = "hello"
        def take(a:) = a
        def run
          [{ a: 1 }].each { |row| x = 1; take(**row) }
          x
        end
      end
    RUBY
    "C.new.run",
    "C#run"
  ],
  [
    "block local variable not shared across iterations",
    <<~RUBY,
      class C
        def take(n, a:) = n
        def run
          out = []
          [{ a: 1 }, { a: 2 }].each { |row| n ||= 0; n += 1; out << take(n, **row) }
          out.last
        end
      end
    RUBY
    "C.new.run",
    "C#run"
  ],
  [
    "predicate symbol key rejected without syntax error",
    <<~RUBY,
      class Order
        def initialize(name:, tags: nil)
          @name = name
          @tags = tags
        end
        def tags = @tags
      end
      [{ ok?: 1 }].each { |row| Order.new(**row) }
    RUBY
    "nil",
    "Order#tags"
  ],
  [
    "empty hash with block arg rejected without syntax error",
    <<~RUBY,
      class Box
        def initialize(label: nil)
          @label = label
        end
        def label = @label
      end
      blk = -> {}
      [{}, { label: "a" }].each { |row| Box.new(**row, &blk) }
    RUBY
    "Box.new(label: 'a').label",
    "Box#label"
  ],
  [
    "private each on Array rejected",
    <<~RUBY,
      class Array
        private :each
      end
      class Order
        def initialize(name:, tags: nil)
          @name = name
          @tags = tags
        end
        def tags = @tags
      end
      [{ name: "tea" }, { name: "cup", tags: ["gift"] }].each { |row| Order.new(**row) } rescue nil
    RUBY
    "Order.new(name: 'cup', tags: 123).tags",
    "Order#tags"
  ]
].freeze
