# frozen_string_literal: true

require "test_helper"

# A value that initialize writes in every object that `new` makes. The app
# hands Class on, so some call may build an object behind initialize, and the type of each of these
# variables holds a nil. A line marked wrong may raise on a nil that some
# object of `new` holds, or names a method that nothing answers.
class BuiltValuesTest < Minitest::Test
  FILES = {
    "app/services/kinds.rb" => "class Kinds\n  ALL = [Class, Module].freeze\nend\n",
    "app/services/summary.rb" => <<~RUBY,
      class Summary
        attr_reader :errors, :sale, :late

        def initialize(name)
          @name = "a"
          @errors = []
          @counts = Hash.new(0)
          @sale = Order.first!
          @maybe = Order.first
          @cleared = "a"
        end

        def valid? = errors.empty?
        def short = @name.upcase
        def total
          @counts[@name] += 1
          @errors << "none" if @counts.empty?
          @counts.fetch(@name)
        end

        def sold
          sale.line_items.size
          @sale.line_items.size
        end

        def spelled = @name.upcsae # wrong
        def spelled_sale = sale.nmae # wrong
        def note = @maybe.note # wrong
        def start = @late = "a"
        def tail = @late.upcase # wrong
        def second_tail = late.upcase # wrong

        def clear
          @cleared = nil
        end

        def cleared
          @cleared.upcase # wrong
        end
      end
    RUBY
    "app/services/summary_page.rb" => <<~RUBY,
      class SummaryPage < Summary
        def errors_left
          @errors.size
        end
      end

      class SummaryReader
        def read = Summary.new("a").errors.size
        def misread = Summary.new("a").errors.sizee # wrong
      end
    RUBY
    # What the checker says only once the nil is out of the way: a block that
    # may not be there, and what a pattern gives. A def of one line has no
    # room for a note.
    "app/services/shelf.rb" => <<~'RUBY',
      class Shelf
        def initialize(text)
          @items = {}
          @text = "#{text}"
          @started = Time.now
        end

        def add(name) = @items[name] = 1
        def each(&) = @items.each_value(&)
        def numbers = @text.scan(/\d+/).map(&:to_i)
        def pairs = @text.scan(/(\w)=(\w)/).map { |key, value| key.upcase + value.strip }
        def misspelled = @items.each_vlaue # wrong
        def misread = @text.scan(/\d+/).map(&:to_ii) # wrong
        def halves = @text.scan(/(\w)=(\w)?/).map { |key, value| key.upcase + value.strip } # wrong
        def cut(name) = @text[name, 2, 3] = "a" # wrong
        def late(name) = @late[name] = 1 # wrong
        def age = Time.now - @started
        def root = Integer.sqrt(@text) # wrong
        def spelled = File.join(@text, @text.upcsae) # wrong
        def asked = defined?(@text) && "#@text#{@text.strip}"

        def fill
          @late = {}
        end
      end
    RUBY
    # A reader that Ruby writes, and a class below whose initialize runs the
    # one that fills the variable.
    "app/services/box.rb" => <<~RUBY,
      class Box
        attr_reader :items

        def initialize
          @items = ["a"]
        end

        def size
          @items.size
        end
      end

      class SmallBox < Box
        def initialize(name)
          super()
          @name = "\#{name}"
        end

        def label
          @name.upcase + items.join
        end
      end

      class ReadBox
        attr_reader :items

        def initialize
          @items = ["a"]
        end

        def size
          @items.size # wrong
        end
      end

      class ReadFirst < ReadBox
        def initialize
          items.size # wrong
          super
        end
      end
    RUBY
    "app/services/half.rb" => <<~RUBY,
      class Half
        def initialize(name)
          return if name == ""

          @name = "a"
        end

        def size
          @name.size # wrong
        end
      end

      class Early
        def initialize
          prepare
          @list = ["a"]
        end

        def prepare
          @list.size # wrong
        end
      end

      class Skipped
        def initialize
          @list = ["a"]
        end

        def size
          @list.size # wrong
        end
      end

      class SkippedMore < Skipped
        def initialize
        end
      end

      class Allocated
        def self.empty = allocate

        def initialize
          @list = ["a"]
        end

        def size
          @list.size # wrong
        end
      end
    RUBY
    # What initialize makes with methods of the object, though a reader gives
    # the variable: each of them is read for a read that comes too early.
    "app/services/parsed.rb" => <<~'RUBY',
      class Parsed
        attr_reader :words, :kind

        def initialize(text)
          @words = parse("#{text}")
          @kind = self.class.kinds.first.to_s
        end

        def self.kinds = %w[a b]
        def count = words.size
        def direct = @words.size
        def shout = @kind.upcase
        def misspelled = words.sizee # wrong

        private

        def parse(text) = clean(text).split(" ")
        def clean(text) = "#{text}".strip
      end

      # What runs before the write reads the reader, in one def or behind another.
      class ParsedEarly
        attr_reader :words

        def initialize(text)
          @words = parse("#{text}")
        end

        private

        def parse(text) = "#{text} #{before}".split(" ")
        def before = words.size # wrong
      end

      class ParsedBySelf
        attr_reader :words

        def initialize(text)
          @words = parse("#{text}")
        end

        def parse(text) = "#{text} #{self.words.size}".split(" ") # wrong
      end

      class ParsedBySend
        attr_reader :words

        def initialize(text)
          @words = parse("#{text}")
        end

        def last = words.size # wrong

        private

        def parse(text) = "#{text} #{public_send(:last)}".split(" ")
      end

      class ParsedAbove
        attr_reader :words

        def initialize(text)
          @words = parse("#{text}")
        end

        def parse(text) = "#{text}".split(",")
      end

      class ParsedBelow < ParsedAbove
        def parse(text) = "#{text} #{words.size}".split(",") # wrong
      end
    RUBY
    # The name of the def around, which Ruby gives as nil outside of all.
    "app/services/walk.rb" => <<~RUBY,
      class Walk
        def initialize
          @rows = ["a"]
        end

        def each(&block)
          return to_enum(__method__) unless block

          @rows.each(&block)
        end

        def pairs = enum_for(__method__) { 1 }
        def event = { name:__method__ }
        def year(text) = text =~ /(\\d+)/ ? $1.upcase : event
        def named = __method__.lenght # wrong
      end
    RUBY
    # A block that is kept: what it takes is not known, and it may not be there.
    "app/services/rule.rb" => <<~RUBY,
      class Rule
        def self.of(name, &test) = new(name, test: test)

        def initialize(name, test: nil)
          @name = name
          @test = test
        end

        def allows?(order) = @test ? @test.call(order) : true

        def refuses?(order)
          return false if order.nil?

          @test ? !@test.call(order, 1) : false
        end

        def bare(order) = @test.call(order) # wrong
        def spelled(order) = @test ? @test.cal(order) : true # wrong
      end
    RUBY
    "app/services/calls.rb" => <<~RUBY
      class Calls
        def run
          Rule.of("a") { |order| order }.allows?(Order.first!)
          Rule.of("b").allows?(Order.first!)
        end
      end
    RUBY
  }.freeze

  def test_a_nil_that_no_object_of_new_holds_is_not_reported
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FILES.each { |path, text| Probe.write(dir, path, text) }
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n", mode: "a")
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      # The types keep the nil, for an object that initialize never saw.
      assert_includes File.read(File.join(dir, "sig/sigfactory/summary.rbs")), "@errors: ::Array[untyped] | nil"
      assert_includes File.read(File.join(dir, "sig/sigfactory/rule.rbs")), "@test: (^(?) -> untyped) | nil"
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline")
      FILES.each do |path, text|
        wrong = text.lines.each_with_index.filter_map { |line, at| at + 1 if line.include?("# wrong") }
        assert_equal wrong, out.scan(/^#{Regexp.escape(path)}:(\d+):\d+: \[error\]/).flatten.map(&:to_i).uniq, out
      end
    end
  end
end
