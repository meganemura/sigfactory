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
    "app/services/half.rb" => <<~RUBY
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
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline")
      FILES.each do |path, text|
        wrong = text.lines.each_with_index.filter_map { |line, at| at + 1 if line.include?("# wrong") }
        assert_equal wrong, out.scan(/^#{Regexp.escape(path)}:(\d+):\d+: \[error\]/).flatten.map(&:to_i).uniq, out
      end
    end
  end
end
