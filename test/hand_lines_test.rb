# frozen_string_literal: true

require "test_helper"
require "json"
require "tmpdir"

# What sigfactory says of the types that someone wrote under sig/ by hand:
# `check` names the ones that leave out a nil the code gives (MissedNils), and
# `assumed` the ones that some value with no type stands behind (HandLines).
class HandLinesTest < Minitest::Test
  GEMSPEC = <<~RUBY
    Gem::Specification.new do |spec|
      spec.name = "desk"
      spec.version = "0.1.0"
      spec.summary = "An invented gem"
      spec.authors = ["Nobody"]
      spec.files = Dir["lib/**/*.rb"]
    end
  RUBY

  # The rows of a command over an invented gem, each as its place and what it
  # says. Both checkers have to give the same.
  def rows(command, ruby, rbs, checkers: %w[scarp steep])
    found = checkers.map do |checker|
      Dir.mktmpdir do |dir|
        { "desk.gemspec" => GEMSPEC, "lib/desk.rb" => ruby, "sig/hand/desk.rbs" => rbs,
          "Steepfile" => "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n" }.each do |path, text|
          FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
          File.write(File.join(dir, path), text)
        end
        with_checker(checker) do
          status, out, err = Shop.sigfactory(dir, command, "--json")
          assert_includes [0, 1], status, err
          out.lines.map { JSON.parse(_1) }.select { _1["path"] }.map { ["#{_1["path"]}:#{_1["line"]}:#{_1["column"]}", _1["id"], _1["message"]] }
        end
      end
    end
    assert_equal 1, found.uniq.size, "the checkers differ: #{found.inspect}"
    found.first
  end

  def with_checker(name)
    before = ENV.fetch("SIGFACTORY_CHECKER", nil)
    ENV["SIGFACTORY_CHECKER"] = name
    yield
  ensure
    ENV["SIGFACTORY_CHECKER"] = before
  end

  def nils(ruby, rbs) = rows("check", ruby, rbs).map { |place, id, message| ["#{place} #{id.delete_prefix("Sigfactory::")}", message] }

  def test_a_variable_that_the_code_gives_a_nil
    found = nils(<<~RUBY, <<~RBS)
      class Desk
        def initialize(rows)
          @first = rows.first
          @size = rows.size
        end

        def pick
          @first = [1, 2].find { _1 > 2 }
        end
      end
    RUBY
      class Desk
        @first: ::Integer
        @size: ::Integer
        def initialize: (::Array[::Integer] rows) -> void
      end
    RBS
    assert_equal [["sig/hand/desk.rbs:2:10 MissedNil",
                   "The signature says `::Integer` for @first of Desk, but it can be nil: `[1, 2].find { _1 > 2 }` gives `(Integer | nil)` at lib/desk.rb:8. Write `::Integer?`, or keep the nil out there"]], found
  end

  def test_a_default_that_is_nil
    found = nils(<<~RUBY, <<~RBS)
      class Desk
        def show(book = nil, page: nil, size: 1) = "\#{book} \#{page} \#{size}"
        def self.open(book = nil) = book.to_s
        def wide(book = nil) = book.to_s
        def any(book = nil) = book.to_s
        def named(book = nil) = book.to_s
      end
    RUBY
      type book = ::Integer?
      class Desk
        def show: (?::Integer book, ?page: ::Integer, ?size: ::Integer) -> ::String
        def self.open: (?::Integer | ::String) -> ::String
        def wide: (?::Integer? book) -> ::String
        def any: (?::Object book) -> ::String
        def named: (?book) -> ::String
      end
    RBS
    assert_equal ["sig/hand/desk.rbs:3:14 MissedNil", "sig/hand/desk.rbs:3:37 MissedNil", "sig/hand/desk.rbs:4:19 MissedNil"], found.map(&:first)
    assert_equal ["The signature says `::Integer` for book of Desk#show, but it can be nil: its default is nil at lib/desk.rb:2. Write `::Integer?`, or keep the nil out there",
                  "The signature says `::Integer` for page of Desk#show, but it can be nil: its default is nil at lib/desk.rb:2. Write `::Integer?`, or keep the nil out there",
                  "The signature says `::Integer | ::String` for book of Desk.open, but it can be nil: its default is nil at lib/desk.rb:3. Write `(::Integer | ::String | nil)`, or keep the nil out there"], found.map(&:last)
  end

  # Where a line of the method itself keeps the nil out, or the variable is one
  # of the class itself and not of its objects.
  def test_whose_variable_it_is_and_what_the_code_rules_out
    ruby = <<~RUBY
      module Shelf
        @top = nil

        def keep(rows)
          one = rows.first
          return unless one

          @top = one
        end
      end

      class Desk
        include Shelf
        class << self
          def open = @count = [1].first
        end
        def several = (@left, @right = nil, 1)
      end
    RUBY
    assert_empty nils(ruby, <<~RBS)
      module Shelf
        @top: ::Integer
        def keep: (::Array[::Integer] rows) -> void
      end
      class Desk
        @count: ::Integer
        @right: ::Integer
      end
    RBS
    assert_equal ["sig/hand/desk.rbs:2:13 MissedNil", "sig/hand/desk.rbs:6:9 MissedNil"], nils(ruby, <<~RBS).map(&:first)
      module Shelf
        self.@top: ::Integer
        def keep: (::Array[::Integer] rows) -> void
      end
      class Desk
        @left: ::Integer
      end
    RBS
  end

  # A value with no type may be a nil that nobody sees. It is no finding, and
  # `assumed` says so for the line it stands behind.
  def test_what_nobody_can_say_is_told_apart
    ruby = <<~RUBY
      require "json"
      class Desk
        def initialize(text) = @rows = JSON.parse(text)
        def sha = @rows["sha"]
        def size = 1
        def label(name) = name.to_s
        def both = label("a") + label(sha.to_s) + label(JSON.parse("1"))
        def unused(name) = name.to_s
      end
    RUBY
    rbs = <<~RBS
      class Desk
        @rows: ::Hash[::String, untyped]
        def initialize: (::String text) -> void
        def sha: () -> ::String
        def size: () -> ::Integer
        def label: (::String name) -> ::String
        def unused: (untyped name) -> ::String
      end
    RBS
    assert_empty nils(ruby, rbs)
    assert_equal [
      ["sig/hand/desk.rbs:2:9", nil, "`::Hash[::String, untyped]` for @rows of Desk: the value has no type at lib/desk.rb:3, and no other place speaks for the type"],
      ["sig/hand/desk.rbs:3:19", nil, "`::String` for text of Desk#initialize: the checker followed no value to it"],
      ["sig/hand/desk.rbs:4:17", nil, "`::String` for the result of Desk#sha: the value has no type at lib/desk.rb:4, and no other place speaks for the type"],
      ["sig/hand/desk.rbs:6:14", nil, "`::String` for name of Desk#label: the value has no type at lib/desk.rb:7, 2 other places agree"],
      ["sig/hand/desk.rbs:7:32", nil, "`::String` for the result of Desk#unused: the value has no type at lib/desk.rb:8, and no other place speaks for the type"]
    ], rows("assumed", ruby, rbs)
  end

  # The hints of the checker are asked for this alone, and none of them is
  # printed: `limit` is no variable of a signature.
  def test_no_hint_of_the_checker_is_printed
    assert_empty nils(<<~RUBY, <<~RBS)
      class Desk
        def initialize
          @first = 1
          # @type var limit: ::Integer
          limit = [1].first
          @last = limit
        end
      end
    RUBY
      class Desk
        @first: ::Integer
      end
    RBS
  end

  # Rails refuses to save an order with no customer, so a line may leave out
  # the nil of a row that is gone. A coupon is optional.
  def test_an_association_that_rails_requires
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir)
      File.write(File.join(dir, "app/services/receipt.rb"), <<~RUBY)
        class Receipt
          def initialize(order)
            @customer = order.customer
            @coupon = order.coupon
          end
        end
      RUBY
      File.write(File.join(dir, "sig/receipt.rbs"), <<~RBS)
        class Receipt
          @customer: ::Customer
          @coupon: ::Coupon
          def initialize: (::Order order) -> void
        end
      RBS
      _, out, = Shop.sigfactory(dir, "check", "--json")
      found = out.lines.map { JSON.parse(_1) }.select { _1["path"] == "sig/receipt.rbs" }
      assert_equal ["The signature says `::Coupon` for @coupon of Receipt, but it can be nil: `order.coupon` gives `(Coupon | nil)` at app/services/receipt.rb:4. Write `::Coupon?`, or keep the nil out there"], found.map { _1["message"] }
    end
  end
end
