# frozen_string_literal: true

# --- whose line it is -------------------------------------------------------

# The control: a nil at a line of its own.
form :control, true, <<~RUBY, <<~RBS
  class Desk
    def initialize(rows) = @first = rows.find { _1 > 0 }
  end
RUBY
  class Desk
    @first: ::Integer
    def initialize: (::Array[::Integer] rows) -> void
  end
RBS

# The signature asks for `a`, so its default is never used; `b` is right.
form :required_by_the_line, false, <<~RUBY, <<~RBS
  class Desk
    def show(a = nil, b = 1) = "\#{a} \#{b}"
  end
RUBY
  class Desk
    def show: (::Integer a, ?::Integer b) -> ::String
  end
RBS

# Two overloads say that the size is left out or given; Tray is another class.
form :overload_and_another_class, false, <<~RUBY, <<~RBS
  class Desk
    def initialize(size = nil) = @label = size.to_s
  end
  class Tray
    def initialize(size = 1) = @label = size.to_s
  end
RUBY
  class Desk
    @label: ::String
    def initialize: () -> void | (::Integer size) -> void
  end
  class Tray
    @label: ::String
    def initialize: (?::Integer size) -> void
  end
RBS

form :keyword_and_another_class, false, <<~RUBY, <<~RBS
  class Desk
    def show(page: nil) = page.to_s
  end
  class Tray
    def show(page: 1) = page.to_s
  end
RUBY
  class Desk
    def show: (page: ::Integer) -> ::String
  end
  class Tray
    def show: (?page: ::Integer) -> ::String
  end
RBS

form :overload_with_nil, false, <<~RUBY, <<~RBS
  class Desk
    def show(book = nil) = book.to_s
  end
RUBY
  class Desk
    def show: (?::Integer book) -> ::String | (?nil book) -> ::String
  end
RBS

form :overload_left_out, false, <<~RUBY, <<~RBS
  class Desk
    def show(book = nil, page = 1) = "\#{book} \#{page}"
  end
RUBY
  class Desk
    def show: () -> ::String | (::Integer book, ?::Integer page) -> ::String
  end
RBS

# The variable that takes the nil is a library's.
form :library_variable, false, <<~RUBY, <<~RBS
  require "delegate"
  class Desk
    def self.fill(rows)
      Class.new do
        define_method(:fill) { @first = rows.find { _1 > 0 } }
      end
    end
  end
  class Tray
    def initialize = @first = 1
  end
RUBY
  class Desk
    def self.fill: (::Array[::Integer] rows) -> untyped
  end
  class Tray
    @first: ::Integer
  end
RBS

form :struct_block, false, <<~RUBY, <<~RBS
  class Desk
    Row = Struct.new(:size) do
      def pick(rows)
        @first = rows.find { _1 > 0 }
      end
    end
    def initialize = @first = 1
  end
RUBY
  class Desk
    @first: ::Integer
    class Row < ::Struct[untyped]
      @first: ::Integer?
      def pick: (::Array[::Integer] rows) -> void
    end
  end
RBS

form :superclass_holds_it, true, <<~RUBY, <<~RBS
  class Shelf
    def initialize = @first = 1
  end
  class Desk < Shelf
    def pick(rows) = @first = rows.find { _1 > 0 }
  end
RUBY
  class Shelf
    @first: ::Integer
  end
  class Desk < Shelf
    def pick: (::Array[::Integer] rows) -> void
  end
RBS

form :rooted_name, true, <<~RUBY, <<~RBS
  module Shop
    class ::Desk
      def pick(rows) = @first = rows.find { _1 > 0 }
    end
    class Desk
      def initialize = @first = 1
    end
  end
RUBY
  module Shop
    class Desk
      @first: ::Integer
    end
  end
  class Desk
    @first: ::Integer
    def pick: (::Array[::Integer] rows) -> void
  end
RBS

form :class_methods, false, <<~RUBY, <<~RBS
  class Desk
    @first = nil
    class << self
      def pick(rows) = @first = rows.find { _1 > 0 }
      attr_reader :first
    end
    def initialize = @first = 1
  end
RUBY
  class Desk
    @first: ::Integer
    self.@first: ::Integer?
    def self.pick: (::Array[::Integer] rows) -> void
    def self.first: () -> ::Integer?
  end
RBS

# --- a nil that cannot come --------------------------------------------------

form :or_raise, false, <<~RUBY, <<~RBS
  class Desk
    def initialize(rows)
      @first = rows.find { _1 > 0 } or raise ArgumentError, "no row"
    end
  end
RUBY
  class Desk
    @first: ::Integer
    def initialize: (::Array[::Integer] rows) -> void
  end
RBS

form :raise_unless, false, <<~RUBY, <<~RBS
  class Desk
    def initialize(rows)
      @first = rows.find { _1 > 0 }
      raise ArgumentError, "no row" unless @first
    end
  end
RUBY
  class Desk
    @first: ::Integer
    def initialize: (::Array[::Integer] rows) -> void
  end
RBS

form :default_after, false, <<~RUBY, <<~RBS
  class Desk
    def initialize(rows)
      @first = rows.find { _1 > 0 }
      @first ||= 1
    end
  end
RUBY
  class Desk
    @first: ::Integer
    def initialize: (::Array[::Integer] rows) -> void
  end
RBS

form :asked_empty, false, <<~RUBY, <<~RBS
  class Desk
    def initialize(rows)
      raise ArgumentError, "no row" if rows.empty?

      @first = rows.find { _1 > 0 }
      @last = rows.find { _1 > 0 }
    end
  end
RUBY
  class Desk
    @first: ::Integer
    @last: ::Integer
    def initialize: (::Array[::Integer] rows) -> void
  end
RBS

form :literal_list, false, <<~RUBY, <<~RBS
  class Desk
    def initialize
      @first = [1, 2].find { _1 > 0 }
      @last = %w[a b].first
      @any = [1, 2].sample
    end
  end
RUBY
  class Desk
    @first: ::Integer
    @last: ::String
    @any: ::Integer
  end
RBS

form :fetched, false, <<~RUBY, <<~RBS
  class Desk
    SIZES = { "a" => 1 }.freeze
    def initialize(rows, sizes)
      @first = rows[0]
      @size = sizes["a"]
      @held = SIZES["a"]
      @sure = sizes.fetch("a")
      @or = rows.find { _1 > 0 } || 1
      @bang = rows.find { _1 > 0 }.to_i
      @if = (one = rows.find { _1 > 0 }) ? one : 2
    end
  end
RUBY
  class Desk
    SIZES: ::Hash[::String, ::Integer]
    @first: ::Integer
    @size: ::Integer
    @held: ::Integer
    @sure: ::Integer
    @or: ::Integer
    @bang: ::Integer
    @if: ::Integer
    def initialize: (::Array[::Integer] rows, ::Hash[::String, ::Integer] sizes) -> void
  end
RBS

form :several_at_once, false, <<~RUBY, <<~RBS
  class Desk
    def initialize(text, rows)
      @key, @value = text.split("=")
      @left, @right = rows
      @one, *@rest = rows
      @a, @b = 1, "b"
      (@c, @d), @e = [1, 2], 3
    end
  end
RUBY
  class Desk
    @key: ::String
    @value: ::String
    @left: ::Integer
    @right: ::Integer
    @one: ::Integer
    @rest: ::Array[::Integer]
    @a: ::Integer
    @b: ::String
    @c: ::Integer
    @d: ::Integer
    @e: ::Integer
    def initialize: (::String text, ::Array[::Integer] rows) -> void
  end
RBS

form :memo, false, <<~RUBY, <<~RBS
  class Desk
    def initialize(rows) = @rows = rows
    def size = @size ||= @rows.size
    def label = @label ||= begin
      "a"
    end
    def pick
      return @first if defined?(@first)
      @first = @rows.find { _1 > 0 } || 0
    end
  end
RUBY
  class Desk
    @rows: ::Array[::Integer]
    @size: ::Integer
    @label: ::String
    @first: ::Integer
    def initialize: (::Array[::Integer] rows) -> void
    def size: () -> ::Integer
    def label: () -> ::String
    def pick: () -> ::Integer
  end
RBS

form :generic, false, <<~RUBY, <<~RBS
  class Desk
    def initialize(rows) = @first = rows.find { _1 > 0 }
    def show(book = nil) = book.to_s
  end
RUBY
  class Desk[T]
    @first: T?
    def initialize: (::Array[T] rows) -> void
    def show: [B] (?B book) -> ::String
  end
RBS

# --- a finding of the checker's that a project asked for ---------------------

STRICT = "  configure_code_diagnostics(Steep::Diagnostic::Ruby.strict)\n"
form :strict_steepfile, true, <<~RUBY, <<~RBS, STRICT
  class Desk
    LIMIT = [1].find { _1 > 0 }
    def initialize(rows)
      @first = rows.find { _1 > 0 }
      # @type var limit: ::Integer
      limit = rows.find { _1 > 0 }
      @last = limit
    end
    def label(book: nil) = book.to_s
  end
RUBY
  class Desk
    LIMIT: ::Integer
    @first: ::Integer
    @last: ::Integer
    def initialize: (::Array[::Integer] rows) -> void
    def label: (book: ::Integer) -> ::String
  end
RBS

# The same for a project that names the one diagnostic.
form :own_severity, true, <<~RUBY, <<~RBS, "  configure_code_diagnostics { |hash| hash[Steep::Diagnostic::Ruby::IncompatibleAssignment] = :error }\n"
  class Desk
    def pick(rows)
      # @type var limit: ::Integer
      limit = rows.find { _1 > 0 }
      limit.succ
    end
  end
RUBY
  class Desk
    def pick: (::Array[::Integer] rows) -> ::Integer
  end
RBS

# --- `assumed`: a place agrees only where the checker settled the type --------

form :assumed_places, false, <<~RUBY, <<~RBS
  require "json"
  class Desk
    def initialize(text)
      @raw = JSON.parse(text)
      @list = [JSON.parse(text)]
      @kept = @raw
      @made = Desk.missing
      @pair = [1, JSON.parse(text)]
      @proc = ->(x) { x }
      @either = text.empty? ? JSON.parse(text) : 1
    end
    def raw = @raw
    def dies = raise("no")
    def early
      return JSON.parse("1") if @raw
      1
    end
    def ask(one, two = 2, three) = [one, two, three]
    def go(rows)
      ask(1, "x")
      ask(*rows)
      take(size: JSON.parse("1"))
      hand(**{ size: 1 })
    end
    def take(size:) = size
    def hand(size:) = size
    def each_one(&block) = [1].each(&block)
    def refused = ask(1, 2, 3, 4)
    def self.missing = JSON.parse("1")
  end
RUBY
  class Desk
    @raw: ::Integer
    @list: ::Array[::Integer]
    @kept: ::Integer
    @made: ::Integer
    @pair: [::Integer, ::Integer]
    @proc: ^(::Integer) -> ::Integer
    @either: ::Integer
    def initialize: (::String text) -> void
    def raw: () -> ::Integer
    def dies: () -> ::Integer
    def early: () -> ::Integer
    def ask: (::Integer one, ?::Integer two, ::String three) -> ::Array[::Integer | ::String]
    def go: (::Array[untyped] rows) -> void
    def take: (size: ::Integer) -> ::Integer
    def hand: (size: ::Integer) -> ::Integer
    def refused: () -> untyped
    def self.missing: () -> untyped
  end
RBS

# --- asked of the repaired version ---------------------------------------------

# The guard speaks of another variable, or lets the nil stay: the nil is told.
form :guard_of_another, true, <<~RUBY, <<~RBS
  class Desk
    def pick(rows)
      @first = rows.find { _1 > 0 }
      raise "no" unless @last
      @last = rows.find { _1 > 1 }
      return unless @last
      @last.succ
    end
  end
RUBY
  class Desk
    @first: ::Integer
    @last: ::Integer
    def pick: (::Array[::Integer] rows) -> ::Integer?
  end
RBS

form :parameters_in_order, true, <<~RUBY, <<~RBS
  class Desk
    def show(one, two = nil, three = 3) = "\#{one} \#{two} \#{three}"
    def self.open(one, two = 2, three = nil) = "\#{one} \#{two} \#{three}"
    def ends(one = nil, two) = "\#{one} \#{two}"
  end
  class Tray < Desk
    def show(one, two = nil, three = 3) = super
  end
RUBY
  class Desk
    def show: (::Integer, ?::Integer, ?::Integer) -> ::String
    def self.open: (::Integer, ?::Integer, ?::Integer) -> ::String
    def ends: (?::Integer, ::Integer) -> ::String
  end
RBS

# A default with no type stands beside calls that agree.
form :assumed_defaults, false, <<~RUBY, <<~RBS
  require "json"
  class Desk
    def called(size = JSON.parse("1")) = size.to_s
    def listed(sizes = [JSON.parse("1")]) = sizes.to_s
    def keyed(sizes: { a: JSON.parse("1") }) = sizes.to_s
    def twice(one = Desk.new.size, two = Tray.new.size) = "\#{one} \#{two}"
    def joined(size = JSON.parse("1") || 1) = size.to_s
    def written(size = 1) = size.to_s
    def size = 1
    def go = called(1) + called + listed([1]) + keyed(sizes: { a: 1 }) + twice(1, 2) + joined(1) + written
  end
  class Tray
    def size = JSON.parse("1")
  end
RUBY
  class Desk
    def called: (?::Integer size) -> ::String
    def listed: (?::Array[::Integer] sizes) -> ::String
    def keyed: (?sizes: ::Hash[::Symbol, ::Integer]) -> ::String
    def twice: (?::Integer one, ?::Integer two) -> ::String
    def joined: (?::Integer size) -> ::String
    def written: (?::Integer size) -> ::String
    def size: () -> ::Integer
    def go: () -> ::String
  end
  class Tray
    def size: () -> untyped
  end
RBS

# No call speaks for these; each default holds a value with no type.
form :assumed_alone, false, <<~RUBY, <<~RBS
  require "json"
  class Desk
    def listed(sizes = [JSON.parse("1")]) = sizes.to_s
    def keyed(sizes: { a: JSON.parse("1") }) = sizes.to_s
    def twice(one = Tray.new.size, two = Desk.new.size) = "\#{one} \#{two}"
    def size = 1
  end
  class Tray
    def size = JSON.parse("1")
  end
RUBY
  class Desk
    def listed: (?::Array[::Integer] sizes) -> ::String
    def keyed: (?sizes: ::Hash[::Symbol, ::Integer]) -> ::String
    def twice: (?::Integer one, ?::Integer two) -> ::String
    def size: () -> ::Integer
  end
  class Tray
    def size: () -> untyped
  end
RBS

# The same faults one step deeper.
form :assumed_deeper, false, <<~'RUBY', <<~RBS
  require "json"
  class Desk
    def nested(sizes = [[JSON.parse("1")]]) = sizes.to_s
    def splat(sizes = [*JSON.parse("1")]) = sizes.to_s
    def spread(sizes: { **JSON.parse("1") }) = sizes.to_s
    def keyed(sizes = { JSON.parse("1") => 1 }) = sizes.to_s
    def held(sizes = [LIMIT]) = sizes.to_s
    def plain(sizes = [1, [2]], names: { a: 1 }) = "#{sizes} #{names}"
    LIMIT = JSON.parse("1")
  end
RUBY
  class Desk
    LIMIT: untyped
    def nested: (?::Array[::Array[::Integer]] sizes) -> ::String
    def splat: (?::Array[::Integer] sizes) -> ::String
    def spread: (?sizes: ::Hash[::Symbol, ::Integer]) -> ::String
    def keyed: (?::Hash[::Symbol, ::Integer] sizes) -> ::String
    def held: (?::Array[::Integer] sizes) -> ::String
    def plain: (?::Array[::Integer | ::Array[::Integer]] sizes, ?names: ::Hash[::Symbol, ::Integer]) -> ::String
  end
RBS

# --- readings of the file in other words, with a hint in the same def ---------
# Beside MissedNil, `check` has to say what it says without this rule.

AGAIN = {
  ranged_rand: ["one = rand(1..6)\n    [1].each { one = nil }\n    rand(1..6).succ", ""],
  or_raise: ["note = nil\n    note ||= raise(\"no note\")\n    note.size", ""],
  wrapped_list: ["Array(any).each { |x| x.upcase }\n    Array(any).first.upcase", ""],
  open_splat: ["take(*any)\n    take(*rows)", ""],
  tested_reader: ["return 1 unless twin.first_one\n    twin.first_one.succ", ""],
  nil_refused: ["rows.find { _1 > 3 }.succ", ""],
  misspelled: ["rows.szie", ""],
  handed: ["given(rows.find { _1 > 3 }) if rows.any?", ""],
  empty_asked: ["return 1 if rows.empty?\n    rows.first.succ\n    rows.max.succ", ""],
  two_yielded: ["{ 1 => 2 }.each { |a| a.succ }\n    { 1 => 2 }.map { |a, b| b.succ }.first.succ", ""]
}.freeze
AGAIN.each do |name, (body, steep)|
  form :"again_#{name}", true, <<~RUBY, <<~RBS, steep
    class Desk
      attr_reader :first_one
      def go(rows, any, twin)
        @first = rows.find { _1 > 0 }
        # @type var limit: ::Integer
        limit = rows.find { _1 > 1 }
        #{body}
      end
      def take(one, two) = [one, two]
      def given(one) = one.succ
    end
  RUBY
    class Desk
      @first: ::Integer
      %a{pure} attr_reader first_one: ::Integer?
      def go: (::Array[::Integer] rows, untyped any, Desk twin) -> untyped
      def take: (::Integer one, ::Integer two) -> untyped
      def given: (::Integer one) -> ::Integer
    end
  RBS
end
