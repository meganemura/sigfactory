# frozen_string_literal: true

require "json"
require "minitest/autorun"
require "open3"
require "rbconfig"
require "tmpdir"

# Runs the three scripts of held_types/ on an invented class with planted wrong types.
class HeldTypesTest < Minitest::Test
  TOOLS = File.expand_path("held_types", __dir__)
  APP = {
    "app/order.rb" => <<~RUBY,
      class Order
        attr_reader :note
        def initialize(note, count: 1)
          @note = note
          @count = count
        end
        def count = @count
        def label = "x"
        def tags = [:a, 1]
        def none = []
        def find(id) = (id > 1 ? self : nil)
        def boom = raise("no")
        def stop = raise("no")
        def safe
          boom
        rescue RuntimeError
          nil
        end
        def pay(gateway) = gateway.charge
        def never = 1
        def rows(*rows, **rest) = rows.size
        def self.make(note) = new(note)
        def pick(flag) = flag ? "s" : 1
        def wide = "a"
      end
    RUBY
    "sig/sigfactory/order.rbs" => <<~RBS,
      class Order
        @note: ::String
        @count: ::Integer
        def note: () -> ::String
        def initialize: (::String note, ?count: ::Integer) -> void
        def count: () -> ::String
        def label: () -> ::String
        def tags: () -> ::Array[::Symbol]
        def none: () -> ::Array[::Symbol]
        def find: (::Integer id) -> ::Order
        def boom: () -> ::Integer
        def stop: () -> bot
        def safe: () -> ::Integer
        def pay: (::_Needs_charge gateway) -> untyped
        def never: () -> ::Integer
        def rows: (*::Integer rows, **::String rest) -> ::Integer
        def self.make: (::String note) -> ::Order
        def pick: (true flag) -> ::String | (false flag) -> ::Integer
      end
      interface _Needs_charge
        def charge: () -> untyped
      end
    RBS
    "sig/hand/order.rbs" => "class Order\n  def wide: () -> (::String | ::Integer | nil)\nend\n",
    "test/order_test.rb" => <<~RUBY
      require "minitest/autorun"
      require_relative "../app/order"
      class OrderTest < Minitest::Test
        class FakePay; def charge = 1; end
        def test_all
          order = Order.make("n")
          %i[count label tags none safe wide].each { order.public_send(_1) }
          [1, 2].each { order.find(_1) }
          [true, false].each { order.pick(_1) }
          order.rows(1, :b, k: "v")
          order.pay(FakePay.new)
          assert_raises(NoMethodError) { order.pay(1) }
          assert_raises(RuntimeError) { order.stop }
          Order.make(FakePay.new)
        end
      end
    RUBY
  }.freeze

  # The forms that one look at a value, or one count of raises, gets wrong.
  EDGES = {
    "app/order.rb" => <<~'RUBY',
      class Order
        def self.other = String
        def self.make = new
        def self.same = self
        def good = 1
        def bad = "x"
      end
      class Reader
        attr_reader :size
        def fill = (@size = 1; true)
      end
      class Lists
        def many = Array.new(100) { _1 == 1 ? "x" : _1 }
        def few = ["x", 1]
        def rest(*n) = n.size
      end
      class Fakes
        def anon = Struct.new(:a).new(1)
        def named = 5
        def mixed(list) = 1
      end
      class Raises
        def close
          raise IOError
        rescue IOError
          nil
        end
        def pay
          raise "no"
        ensure
          close
        end
        def plain = raise("no")
        def never
          raise "no"
        ensure
          return nil
        end
      end
      class Aliased
        def label = "x"
        alias old_label label
        def label = old_label.size
      end
      class Pair
        def join(a, b) = "x"
      end
      class Members
        def flat = "a"
        def nested = "a"
      end
      class Lefts
        def quiet
          raise IOError
        rescue IOError
          nil
        end
        def same
          begin
            raise "a"
          ensure
            raise IOError
          end
        rescue IOError
          nil
        end
        def same_bot
          begin
            raise "a"
          ensure
            raise IOError
          end
        rescue IOError
          nil
        end
        def deep = raise("a")
        def swap
          deep
        ensure
          raise IOError
        end
        def outer
          swap
        rescue IOError
          nil
        end
        def go
          quiet
          nil
        end
        def stop
          raise "x"
        ensure
          quiet
        end
        def stop2 = stop
        def through = [1].each { stop2 }
      end
      class Early
        def self.names = ["a"]
        def bad = "x"
      end
    RUBY
    "sig/sigfactory/order.rbs" => <<~'RBS',
      class Order
        def self.other: () -> self
        def self.make: () -> instance
        def self.same: () -> self
        def good: () -> ::Integer
        def bad: () -> ::Integer
      end
      class Reader
        @size: ::Integer
        def size: () -> ::Integer
        def fill: () -> bool
      end
      class Lists
        def many: () -> ::Array[::Integer]
        def few: () -> ::Array[::Integer]
        def rest: (*::Integer n) -> ::Integer
      end
      class Fakes
        def anon: () -> ::Order
        def named: () -> ::Order
        def mixed: (::Array[::Order] list) -> ::Integer
      end
      class Raises
        def close: () -> nil
        def pay: () -> ::Integer
        def plain: () -> ::Integer
        def never: () -> bot
      end
      class Aliased
        def label: () -> ::Integer
        def old_label: () -> ::String
      end
      class Pair
        def join: (::Integer a, ::String b) -> ::String | (::String a, ::Integer b) -> ::String
      end
      class Members
        def flat: () -> (::String | ::Integer)
        def nested: () -> (::String | ::Integer)?
      end
      class Lefts
        def quiet: () -> ::Integer
        def same: () -> ::Integer
        def same_bot: () -> bot
        def deep: () -> bot
        def swap: () -> bot
        def outer: () -> ::Integer
        def go: () -> ::Integer
        def stop: () -> bot
        def stop2: () -> bot
        def through: () -> ::Integer
      end
      class Early
        def self.names: () -> ::Array[::String]
        def bad: () -> ::Integer
      end
    RBS
    "test/order_test.rb" => <<~'RUBY'
      require "minitest/autorun"
      require_relative "../app/order"
      class OrderTest < Minitest::Test
        class FakeOrder; end
        Early.names.each { |name| define_method("test_#{name}") { assert_equal "x", Early.new.bad } }
        def test_all
          Order.other; Order.make; Order.same; Order.new.good; Order.new.bad
          assert_nil Reader.new.size
          Reader.new.fill
          l = Lists.new; l.many; l.few; l.rest(*([1] * 50), "x")
          f = Fakes.new; f.anon; f.named; f.mixed([FakeOrder.new, 5])
          r = Raises.new; r.never
          %i[pay plain].each { |m| assert_raises(RuntimeError) { r.public_send(m) } }
          assert_equal 1, Aliased.new.label
          Pair.new.join("a", "b")
          left = Lefts.new
          %i[quiet same same_bot outer go].each { left.public_send(_1) }
          assert_raises(RuntimeError) { left.through }
          Members.new.flat; Members.new.nested
        end
      end
    RUBY
  }.freeze

  # Calls that a trace shows in the same way as harmless ones.
  LOOKALIKES = {
    "app/order.rb" => <<~'RUBY',
      class Order
        def lines(count = 5) = true
        def lines_key(count: 5) = true
        def required(count) = true
        def unused(_, _) = true
        def named(_a, _b) = true
        def mixed(a, b) = "x"
        def halted
          catch(:done) do
            raise "no"
          ensure
            throw :done
          end
          nil
        end
        def by_library
          Quiet.call
          nil
        end
        def rescued
          raise "no" rescue nil
          nil
        end
        def never
          raise "no"
        ensure
          return nil
        end
        alias old_never never
        def stop(flag) = raise("no")
        def stop_one = raise("no")
        def hot(n) = n > 5000 ? nil : 1
        def cold(n) = n > 4999 ? nil : 1
        def each_item(&block) = 1
        def set(s) = true
        def rec(s) = true
        def arr(s) = true
      end
      class Reader
        attr_reader :size
        def initialize(size = nil)
          @size = size if size
        end
        def ready? = true
      end
      class Reader2
        attr_reader :size
        def initialize(size = nil)
          @size = size if size
        end
        def ready? = true
      end
      class Shop
        attr_reader :seen
        def initialize
          reader = Reader.new
          reader.ready?
          @seen = reader.size
        end
      end
      class Shop2
        def open
          reader = Reader2.new
          reader.ready?
          reader.size
        end
      end
    RUBY
    "sig/sigfactory/order.rbs" => <<~'RBS',
      class Order
        def lines: (?::Integer count) -> bool
        def lines_key: (?count: ::Integer) -> bool
        def required: (::Integer count) -> bool
        def unused: (::Integer _, ::String _) -> bool
        def named: (::Integer _a, ::String _b) -> bool
        def mixed: (::Order a, ::String b) -> ::String | (::String a, ::Integer b) -> ::String
        def halted: () -> bot
        def by_library: () -> bot
        def rescued: () -> bot
        def never: () -> bot
        def old_never: () -> bot
        def stop: (true flag) -> bot | (false flag) -> ::Integer
        def stop_one: () -> ::Integer
        def hot: (::Integer n) -> ::Integer?
        def cold: (::Integer n) -> ::Integer?
        def each_item: () { (::Integer) -> void } -> ::Integer | () -> ::String
        def set: (::Set[::Order] s) -> bool
        def rec: ({ a: ::Order } s) -> bool
        def arr: (::Array[::Order] s) -> bool
      end
      class Reader
        @size: ::Integer
        def size: () -> ::Integer
        def ready?: () -> bool
      end
      class Reader2
        @size: ::Integer
        def size: () -> ::Integer
        def ready?: () -> bool
      end
      class Shop
        def seen: () -> untyped
      end
      class Shop2
        def open: () -> untyped
      end
    RBS
    "test/order_test.rb" => <<~'RUBY'
      require "minitest/autorun"
      module Quiet
        def self.call
          raise "no"
        ensure
          return nil
        end
      end
      require_relative "../app/order"
      class OrderTest < Minitest::Test
        class FakeOrder; end
        def test_all
          o = Order.new
          o.lines(1); o.lines(nil)
          o.lines_key(count: 1); o.lines_key(count: nil)
          o.required(1); o.required(nil)
          o.unused(1, "x"); o.named(1, "x")
          f = FakeOrder.new
          o.mixed(f, "x")
          assert_nil o.halted; assert_nil o.by_library; assert_nil o.rescued; assert_nil o.never; assert_nil o.old_never
          assert_raises(RuntimeError) { o.stop(false) }
          assert_raises(RuntimeError) { o.stop_one }
          5001.times { |n| o.hot(n + 1) }
          5000.times { |n| o.cold(n + 1) }
          assert_equal 1, o.each_item
          o.set(Set[f]); o.rec({ a: f }); o.arr([f])
          Reader.new(1).ready?; Reader2.new(1).ready?
          assert_nil Shop.new.seen
          assert_nil Shop2.new.open
        end
      end
    RUBY
  }.freeze

  # Calls that more than one overload may take, and values that a later one hides.
  DOUBTS = {
    "app/order.rb" => <<~'RUBY',
      class Order
        def pick(count = 5) = "s"
        def pick_required(count) = "s"
        def key_pick(count: 5) = "s"
        def key_pick_required(count:) = "s"
        def maybe(n = nil) = 1
        def maybe_split(n) = 1
        def two(a, b = 2) = 1
        def first_fit(flag) = 1
        def first_fit_apart(flag) = 1
        def drop(flag)
          raise "no" if flag
          1
        ensure
          return nil if flag
        end
        def drop_plain(flag) = flag ? nil : 1
        def drop_alone
          raise "no"
        ensure
          return nil
        end
        def rec(s) = true
        def rec_real(s) = true
        def rec_whole(s) = true
        def rec_int(s) = true
        def many(*all) = true
        def many_one(*all) = true
      end
      class Inside
        attr_reader :size, :seen
        def initialize
          @seen = label
          @size = 1
        end
        def label = size.inspect
      end
      class Outside
        attr_reader :size
        def fill = (@size = 1; true)
        def label = size.inspect
      end
    RUBY
    "sig/sigfactory/order.rbs" => <<~'RBS',
      class Order
        def pick: (?::Integer count) -> ::String | (nil count) -> ::Integer
        def pick_required: (::Integer count) -> ::String | (nil count) -> ::Integer
        def key_pick: (?count: ::Integer) -> ::String | (count: nil) -> ::Integer
        def key_pick_required: (count: ::Integer) -> ::String | (count: nil) -> ::Integer
        def maybe: () -> ::String | (::Integer n) -> ::Integer
        def maybe_split: (nil n) -> ::String | (::Integer n) -> ::Integer
        def two: (::Integer a) -> ::String | (::Integer a, ::Integer b) -> ::Integer
        def first_fit: (true flag) -> ::String | (bool flag) -> ::Integer
        def first_fit_apart: (true flag) -> ::String | (false flag) -> ::Integer
        def drop: (bool flag) -> ::Integer
        def drop_plain: (bool flag) -> ::Integer
        def drop_alone: () -> ::Integer
        def rec: ({ a: ::Order, b: ::Integer } s) -> bool
        def rec_real: ({ a: ::Order, b: ::Integer } s) -> bool
        def rec_whole: ({ a: ::Order, b: ::Integer } s) -> bool
        def rec_int: ({ 1 => ::Order } s) -> bool
        def many: (*::Order all) -> bool | (*::String all) -> bool
        def many_one: (*::Order all) -> bool
      end
      class Inside
        @size: ::Integer
        @seen: ::String
        def initialize: () -> void
        def size: () -> ::Integer
        def seen: () -> ::String
        def label: () -> ::String
      end
      class Outside
        @size: ::Integer
        def size: () -> ::Integer
        def fill: () -> bool
        def label: () -> ::String
      end
    RBS
    "test/order_test.rb" => <<~'RUBY'
      require "minitest/autorun"
      require_relative "../app/order"
      class OrderTest < Minitest::Test
        class FakeOrder; end
        def test_all
          o = Order.new
          f = FakeOrder.new
          assert_equal %w[s s s s], [o.pick(nil), o.pick_required(nil), o.key_pick(count: nil), o.key_pick_required(count: nil)]
          assert_equal [1, 1, 1], [o.maybe, o.maybe_split(nil), o.two(1)]
          assert_equal [1, 1], [o.first_fit(true), o.first_fit_apart(true)]
          assert_equal [1, nil], [o.drop(false), o.drop(true)]
          assert_equal [1, nil], [o.drop_plain(false), o.drop_plain(true)]
          assert_nil o.drop_alone
          o.rec({ a: f }); o.rec_real({ a: o }); o.rec_whole({ a: f, b: 1 }); o.rec_int({ 1 => f })
          o.many(f); o.many_one(f)
          assert_equal "nil", Inside.new.seen
          out = Outside.new
          assert_equal "nil", out.label
          out.fill
        end
      end
    RUBY
  }.freeze

  # Variables that an object has not set yet, or no longer has.
  UNSET = {
    "app/order.rb" => <<~'RUBY',
      class Card
        attr_reader :size
        def initialize(size = nil)
          @size = size if size
        end
      end
      class CardTouched
        attr_reader :size
        def initialize(size = nil)
          @size = size if size
        end
        def ready? = true
      end
      class Cleared
        attr_reader :size
        def initialize = @size = 1
        def clear = (remove_instance_variable(:@size); true)
      end
      class Base
        attr_reader :size
        def initialize = @size = 1
      end
      class Sub < Base
        def initialize; end
      end
      class Desk
        def fill = (@size = 1; true)
        def label = @size.inspect
      end
      class DeskSet
        def fill = (@size = nil; true)
        def label = @size.inspect
      end
      class Swap
        def run
          @size = "x"
          seen = @size.upcase
          @size = 1
          seen
        end
      end
      class SwapStays
        def run
          @size = "x"
          @size.upcase
        end
      end
      class Order
        def shifted(list, first = list.shift) = true
        def shifted_apart(list) = true
        def bad_default(n = raise("no")) = 1
        def after_default = (bad_default rescue nil; nil)
        def bad_body = raise("no")
        def after_body = (bad_body rescue nil; nil)
      end
    RUBY
    "sig/sigfactory/order.rbs" => <<~'RBS',
      class Card
        @size: ::Integer
        def initialize: (?::Integer? size) -> void
        def size: () -> ::Integer
      end
      class CardTouched
        @size: ::Integer
        def initialize: (?::Integer? size) -> void
        def size: () -> ::Integer
        def ready?: () -> bool
      end
      class Cleared
        @size: ::Integer
        def initialize: () -> void
        def size: () -> ::Integer
        def clear: () -> bool
      end
      class Base
        @size: ::Integer
        def initialize: () -> void
        def size: () -> ::Integer
      end
      class Sub < Base
        def initialize: () -> void
      end
      class Desk
        @size: ::Integer
        def fill: () -> bool
        def label: () -> ::String
      end
      class DeskSet
        @size: ::Integer
        def fill: () -> bool
        def label: () -> ::String
      end
      class Swap
        @size: ::Integer
        def run: () -> ::String
      end
      class SwapStays
        @size: ::Integer
        def run: () -> ::String
      end
      class Order
        def shifted: (::Array[::Integer] list, ?::String first) -> bool
        def shifted_apart: (::Array[::Integer] list) -> bool
        def bad_default: (?::Integer n) -> ::Integer
        def after_default: () -> ::Integer
        def bad_body: () -> ::Integer
        def after_body: () -> ::Integer
      end
    RBS
    "test/order_test.rb" => <<~'RUBY'
      require "minitest/autorun"
      require_relative "../app/order"
      class OrderTest < Minitest::Test
        def test_all
          assert_equal [1, nil], [Card.new(1).size, Card.new.size]
          c = CardTouched.new; c.ready?
          assert_equal [1, nil], [CardTouched.new(1).size, c.size]
          l = Cleared.new; l.clear
          assert_nil l.size
          assert_equal [1, nil], [Base.new.size, Sub.new.size]
          assert_nil Order.new.after_default; assert_nil Order.new.after_body
          d = Desk.new
          assert_equal "nil", d.label
          d.fill
          s = DeskSet.new; s.fill
          assert_equal "nil", s.label
          assert_equal %w[X X], [Swap.new.run, SwapStays.new.run]
          Order.new.shifted(["x", 1]); Order.new.shifted_apart(["x", 1])
        end
      end
    RUBY
  }.freeze

  # Readers that Ruby makes, on objects of every kind.
  READERS = {
    "app/order.rb" => <<~'RUBY',
      class Card
        attr_reader :size
        def initialize(size = nil)
          @size = size if size
        end
      end
      class Shop
        def initialize = @seen = Card.new.size.inspect
        def seen = @seen
      end
      class CardApart
        attr_reader :size
        def initialize(size = nil)
          @size = size if size
        end
      end
      class ShopApart
        def open = CardApart.new.size.inspect
      end
      class Node
        attr_reader :size, :inner
        def initialize(size, inner = false)
          @size = size if size
          @inner = Node.new(nil).size.inspect if inner
        end
      end
      module Sized
        attr_reader :size
        def fill(size) = (@size = size; true)
      end
      class Included
        include Sized
        def initialize = @size = 1
      end
      class Taker
        def initialize = @size = 1
      end
      module SizedApart
        attr_reader :size
        def fill(size) = (@size = size; true)
      end
      class IncludedApart
        include SizedApart
        def initialize = @size = 1
      end
      class TakerApart
        include SizedApart
        def initialize = @size = 1
      end
      module Late
        attr_reader :size
        def fill(size) = (@size = size; true)
      end
      class LateHome
        include Late
        def initialize = @size = 1
      end
      class LateTaker
        def initialize = @size = 1
      end
      class Renamed
        attr_reader :total
        alias size total
        def initialize = (@size = 1; @total = "x")
      end
      class RenamedApart
        attr_reader :size
        def initialize = (@size = "x"; @total = 1)
      end
      class Twice
        attr_reader :size
        def initialize = @size = 1
      end
      class TwiceApart
        def initialize = @size = 1
        def size = @size
      end
      class RenamedRight
        attr_reader :total
        alias size total
        def initialize = (@size = 1; @total = "x")
      end
    RUBY
    "sig/sigfactory/order.rbs" => <<~'RBS',
      class Card
        @size: ::Integer
        def initialize: (?::Integer? size) -> void
        def size: () -> ::Integer
      end
      class Shop
        @seen: ::String
        def initialize: () -> void
        def seen: () -> ::String
      end
      class CardApart
        @size: ::Integer
        def initialize: (?::Integer? size) -> void
        def size: () -> ::Integer
      end
      class ShopApart
        def open: () -> ::String
      end
      class Node
        @size: ::Integer
        @inner: ::String?
        def initialize: (::Integer? size, ?bool inner) -> void
        def size: () -> ::Integer
        def inner: () -> ::String?
      end
      module Sized
        @size: ::Integer
        def size: () -> ::Integer
        def fill: (untyped size) -> bool
      end
      class Included
        include ::Sized
        def initialize: () -> void
      end
      class Taker
        def initialize: () -> void
      end
      module SizedApart
        @size: ::Integer
        def size: () -> ::Integer
        def fill: (untyped size) -> bool
      end
      class IncludedApart
        include ::SizedApart
        def initialize: () -> void
      end
      class TakerApart
        include ::SizedApart
        def initialize: () -> void
      end
      module Late
        @size: ::Integer
        def size: () -> ::Integer
        def fill: (untyped size) -> bool
      end
      class LateHome
        include ::Late
        def initialize: () -> void
      end
      class LateTaker
        def initialize: () -> void
      end
      class Renamed
        @size: ::Integer
        @total: ::String
        def total: () -> ::String
        def size: () -> ::Integer
        def initialize: () -> void
      end
      class RenamedApart
        @size: ::String
        @total: ::Integer
        def size: () -> ::Integer
        def initialize: () -> void
      end
      class Twice
        @size: ::Integer
        def initialize: () -> void
        def size: () -> ::String | () -> ::Integer
      end
      class TwiceApart
        @size: ::Integer
        def initialize: () -> void
        def size: () -> ::String | () -> ::Integer
      end
      class RenamedRight
        @size: ::Integer
        @total: ::String
        def total: () -> ::String
        def size: () -> ::String
        def initialize: () -> void
      end
    RBS
    "test/order_test.rb" => <<~'RUBY'
      require "minitest/autorun"
      require_relative "../app/order"
      class OrderTest < Minitest::Test
        def test_all
          assert_equal 1, Card.new(1).size
          assert_equal "nil", Shop.new.seen
          assert_equal 1, CardApart.new(1).size
          assert_equal "nil", ShopApart.new.open
          assert_equal "nil", Node.new(1, true).inner
          Included.new.fill(1)
          t = Taker.new.extend(Sized); t.fill("x"); assert_equal "x", t.size
          IncludedApart.new.fill(1); t = TakerApart.new; t.fill("x"); assert_equal "x", t.size
          LateHome.new.fill(1); LateTaker.new
          LateTaker.include(Late); t = LateTaker.new; t.fill("x"); assert_equal "x", t.size
          assert_equal "x", Renamed.new.size; assert_equal "x", RenamedApart.new.size
          Twice.new.size; TwiceApart.new.size
          assert_equal "x", RenamedRight.new.size
        end
      end
    RUBY
  }.freeze

  # A value that the next method replaces, and classes with their own idea of Ruby's methods.
  REPLACED = {
    "app/order.rb" => <<~'RUBY',
      class Card
        attr_accessor :size
        def initialize = @size = 1
        def reset = (@size = 1; true)
      end
      class CardApart
        attr_accessor :size
        def initialize = @size = 1
        def look = true
      end
      class Clean
        attr_reader :size
        def initialize(size)
          @size = size
          clean
        end
        def clean = (@size = size.to_s.size; true)
      end
      class CleanApart
        attr_reader :size
        def initialize(size)
          @size = size
          look
          @size = 1
        end
        def look = size.to_s.size
      end
      class Plain
        def initialize = @size = 1
        def reset = (old = @size; @size = 1; old.to_s)
      end
      class PlainApart
        def initialize = @size = 1
        def look = @size.to_s
      end
      class Tree
        def self.ancestors(id) = [id]
        def look = "x"
      end
      class TreeApart
        def look = "x"
      end
      class Log
        LINES = []
      end
      class Proxy < BasicObject
        undef_method :equal?
        def initialize = ready
        def ready = true
        def method_missing(name, *) = (::Log::LINES << name; false)
      end
      class Key
        def initialize = ready
        def ready = true
        def equal?(other) = (Log::LINES << :asked; super)
      end
      class Bag < Hash
        %i[key? fetch size each_pair].each { |name| define_method(name) { |*| ::Log::LINES << name; super() } }
      end
      class Maker
        def bag = Bag.new.tap { _1[:a] = "x" }
      end
    RUBY
    "sig/sigfactory/order.rbs" => <<~'RBS',
      class Card
        @size: ::Integer
        def size: () -> ::Integer
        def size=: (untyped) -> untyped
        def initialize: () -> void
        def reset: () -> bool
      end
      class CardApart
        @size: ::Integer
        def size: () -> ::Integer
        def size=: (untyped) -> untyped
        def initialize: () -> void
        def look: () -> bool
      end
      class Clean
        @size: ::Integer
        def size: () -> ::Integer
        def initialize: (untyped size) -> void
        def clean: () -> bool
      end
      class CleanApart
        @size: ::Integer
        def size: () -> ::Integer
        def initialize: (untyped size) -> void
        def look: () -> ::Integer
      end
      class Plain
        @size: ::Integer
        def initialize: () -> void
        def reset: () -> ::String
      end
      class PlainApart
        @size: ::Integer
        def initialize: () -> void
        def look: () -> ::String
      end
      class Tree
        def self.ancestors: (untyped id) -> ::Array[untyped]
        def look: () -> ::Integer
      end
      class TreeApart
        def look: () -> ::Integer
      end
      class Proxy < BasicObject
        def initialize: () -> void
        def ready: () -> bool
      end
      class Key
        def initialize: () -> void
        def ready: () -> bool
      end
      class Maker
        def bag: () -> { a: ::Integer }
      end
    RBS
    "test/order_test.rb" => <<~'RUBY'
      require "minitest/autorun"
      require_relative "../app/order"
      class OrderTest < Minitest::Test
        def test_all
          c = Card.new; c.size = "x"; assert_equal "x", c.size; c.reset
          c = CardApart.new; c.size = "x"; assert_equal "x", c.size; c.look
          assert_equal 3, Clean.new("abc").size
          assert_equal 1, CleanApart.new("abc").size
          c = Plain.new; c.instance_variable_set(:@size, "x"); assert_equal "x", c.reset
          c = PlainApart.new; c.instance_variable_set(:@size, "x"); assert_equal "x", c.look
          assert_equal "x", Tree.new.look; assert_equal "x", TreeApart.new.look
          Proxy.new; Key.new; Maker.new.bag
          assert_equal [], Log::LINES
        end
      end
    RUBY
  }.freeze

  # A timeout, a class that is loaded again, and a test with a method named as one of Ruby's.
  LATE = {
    "app/rate.rb" => <<~'RUBY',
      class Rate
        def value = 1
      end
    RUBY
    "app/order.rb" => <<~'RUBY',
      require "timeout"
      class Slow < StandardError; end
      class Poll
        def tick = 1
        def turns(most)
          n = 0
          n += tick while n < most
          n
        end
        def wait(most) = Timeout.timeout(0.2, Slow) { turns(most) }
      end
      class Payment
        def label(kind) = kind.to_s
      end
      class Desk
        def rate = Rate.new
      end
      class Shelf
        def keep(rate) = @rate = rate
        def give = @rate
      end
    RUBY
    "sig/sigfactory/order.rbs" => <<~'RBS',
      class Slow < ::StandardError
      end
      class Poll
        def tick: () -> ::Integer
        def turns: (::Integer most) -> ::Integer
        def wait: (::Integer most) -> ::Integer
      end
      class Payment
        def label: (::Symbol kind) -> ::String
      end
      class Rate
        def value: () -> ::Integer
      end
      class Desk
        def rate: () -> ::Rate
      end
      class Shelf
        @rate: untyped
        def keep: (untyped rate) -> untyped
        def give: () -> ::Rate
      end
    RBS
    "test/order_test.rb" => <<~'RUBY'
      require "minitest/autorun"
      load File.expand_path("../app/rate.rb", __dir__)
      require_relative "../app/order"
      class CardTest < Minitest::Test
        def method = :card
        def test_label = assert_equal("card", Payment.new.label(method))
      end
      class OrderTest < Minitest::Test
        def test_wait
          ended = Array.new(3) { Poll.new.wait(600_000) && :came_back rescue :slow }
          assert_equal [:slow] * 3, ended
        end
        def test_loaded_again
          Desk.new.rate
          old = Rate.new
          Object.send(:remove_const, :Rate)
          load File.expand_path("../app/rate.rb", __dir__)
          assert_instance_of Rate, Desk.new.rate
          shelf = Shelf.new
          shelf.keep(old)
          refute_kind_of Rate, shelf.give
        end
      end
    RUBY
  }.freeze

  # A class whose block runs before it has a name, a stubbed Process.pid, and a trap.
  RARE = {
    "app/order.rb" => <<~'RUBY',
      Money = Data.define(:cents) do
        def self.zero = new(cents: 0)
        def self.label(money) = money.cents
        const_set(:ZERO, zero)
      end
      class Lock
        def owner = "lock.#{Process.pid}"
      end
      class Order
        def total(text) = text ? "x" : 1
      end
      class Slow < StandardError; end
      class Poll
        def tick = 1
        def turns(most)
          n = 0
          n += tick while n < most
          n
        end
      end
    RUBY
    "sig/sigfactory/order.rbs" => <<~'RBS',
      class Money < ::Data
        def self.zero: () -> ::String
        def self.label: (::Money money) -> ::String
      end
      class Lock
        def owner: () -> ::String
      end
      class Order
        def total: (bool text) -> ::Integer
      end
      class Slow < ::StandardError
      end
      class Poll
        def tick: () -> ::Integer
        def turns: (::Integer most) -> ::Integer
      end
    RBS
    "test/order_test.rb" => <<~'RUBY'
      require "minitest/autorun"
      require_relative "../app/order"
      class MoneyTest < Minitest::Test
        def test_all
          assert_equal 0, Money.zero.cents
          assert_equal 1, Money.label(Money.new(cents: 1))
        end
      end
      class LockTest < Minitest::Test
        i_suck_and_my_tests_are_order_dependent! if respond_to?(:i_suck_and_my_tests_are_order_dependent!)
        def self.runnable_methods = %w[test_a_total test_b_lock test_c_total]
        def test_a_total = assert_equal("x", Order.new.total(true))
        def test_b_lock
          real = Process.method(:pid)
          Process.define_singleton_method(:pid) { 42 }
          assert_equal "lock.42", Lock.new.owner
        ensure
          Process.define_singleton_method(:pid, real)
        end
        def test_c_total = assert_equal(1, Order.new.total(false))
      end
      class PollTest < Minitest::Test
        MOST = 200_000
        def test_wait
          trap("USR1") { raise Slow }
          ended = Array.new(3) do
            Thread.new { sleep 0.2; Process.kill("USR1", Process.pid) }
            begin
              Poll.new.turns(MOST); :came_back
            rescue Slow
              :slow
            end
          end
          assert_equal [:slow] * 3, ended
        end
      end
    RUBY
  }.freeze

  # Wrong nils ahead of a raise that is rescued later, and a class in a block that has no name yet.
  AHEAD = {
    "vendor/store.rb" => <<~'RUBY',
      class Store
        def self.transaction(record)
          done = false
          yield
          done = true
        ensure
          record.rolled_back unless done
        end
      end
    RUBY
    "app/order.rb" => <<~'RUBY',
      class Full < StandardError; end
      class Order
        def rolled_back = @note = nil
      end
      class OrderApart
        def rolled_back = @note = nil
      end
      class Tree
        def root(x) = nil
        def root_apart(x) = nil
        def depth(node) = depth(node) + 1
      end
      Money = Data.define(:cents) do
        set_temporary_name("money of now")
        def self.label(money) = 1
        const_set(:ZERO, new(cents: label(nil)))
      end
    RUBY
    "sig/sigfactory/order.rbs" => <<~'RBS',
      class Full < ::StandardError
      end
      class Order
        def rolled_back: () -> ::String
      end
      class OrderApart
        def rolled_back: () -> ::String
      end
      class Tree
        def root: (untyped x) -> ::Integer
        def root_apart: (untyped x) -> ::Integer
        def depth: (untyped node) -> ::Integer
      end
      class Money < ::Data
        def self.label: (untyped money) -> ::String
      end
    RBS
    "test/order_test.rb" => <<~'RUBY'
      require "minitest/autorun"
      require_relative "../vendor/store"
      require_relative "../app/order"
      class OrderTest < Minitest::Test
        def test_rolls_back
          assert_raises(Full) { Store.transaction(Order.new) { raise Full } }
        end
        def test_lambda
          Tree.new.root(1)
          deep = -> { deep.() }
          assert_raises(SystemStackError) { deep.() }
        end
        def test_block = assert_equal(1, Money.label(Money::ZERO))
      end
    RUBY
  }.freeze

  # Defs that come back by a `return` in a block or a rescue, called by a method written in C.
  JUMPS = {
    "app/order.rb" => <<~'RUBY',
      class Order
        def initialize(notes) = @notes = notes
        # Wrong: a String for `::Integer?`.
        def long
          @notes.each { |note| return note if note.size > 2 }
          nil
        end
        def long_apart = @notes.find { |note| note.size > 2 }
        def read
          Integer(@notes.first)
        rescue ArgumentError
          return @notes.first
        end
        def read_apart
          Integer(@notes.first)
        rescue ArgumentError
          @notes.first
        end
        def parse(note)
          Integer(note)
        rescue ArgumentError
          return note
        end
        def parse_apart(note)
          Integer(note)
        rescue ArgumentError
          note
        end
        # Right: a String for `::String`.
        def title
          @notes.each { |note| return note if note.size > 2 }
          "none"
        end
        def title_apart = @notes.find { |note| note.size > 2 } || "none"
        # Wrong, and called by a plain call.
        def plain
          @notes.each { |note| return note if note.size > 2 }
          nil
        end
      end
      class Row
        def by_inject(_row = nil) = [1].each { return "x" }
        def by_each_obj(_row) = [1].each { return "x" }
        def by_proc(_row = nil) = proc { return "x" }.call
        def by_ensure(_row = nil) = begin; 1; ensure; [1].each { return "x" }; end
        def by_modifier(_row = nil) = (Integer("x") rescue return "x")
        def by_nested(_row = nil) = [[1]].each { |list| list.each { return "x" } }
        def by_send(_row = nil) = [1].each { return "x" }
        def by_try(_row = nil) = [1].each { return "x" }
        def by_loop(_row = nil) = loop { return "x" }
        def by_for(_row = nil) = (for _ in [1] do return "x" end)
        def by_while(_row = nil) = (while true do return "x" end)
        def by_begin(_row = nil)
          return "x"
        rescue ArgumentError
          1
        ensure
          2
        end
        def by_body(_row = nil)
          return "x"
        ensure
          2
        end
        def self.call(_row) = [1].each { return "x" }
      end
    RUBY
    "sig/sigfactory/order.rbs" => <<~'RBS',
      class Order
        @notes: ::Array[::String]
        def initialize: (::Array[::String] notes) -> void
        def long: () -> ::Integer?
        def long_apart: () -> ::Integer?
        def read: () -> ::Integer?
        def read_apart: () -> ::Integer?
        def parse: (::String note) -> ::Integer?
        def parse_apart: (::String note) -> ::Integer?
        def title: () -> ::String
        def title_apart: () -> ::String
        def plain: () -> ::Integer?
      end
      class Row
        def self.call: (untyped _row) -> ::Integer?
        def by_inject: (?untyped _row) -> ::Integer?
        def by_each_obj: (?untyped _row) -> ::Integer?
        def by_proc: (?untyped _row) -> ::Integer?
        def by_ensure: (?untyped _row) -> ::Integer?
        def by_modifier: (?untyped _row) -> ::Integer?
        def by_nested: (?untyped _row) -> ::Integer?
        def by_send: (?untyped _row) -> ::Integer?
        def by_try: (?untyped _row) -> ::Integer?
        def by_loop: (?untyped _row) -> ::Integer?
        def by_for: (?untyped _row) -> ::Integer?
        def by_while: (?untyped _row) -> ::Integer?
        def by_begin: (?untyped _row) -> ::Integer?
        def by_body: (?untyped _row) -> ::Integer?
      end
    RBS
    "test/order_test.rb" => <<~'RUBY'
      require "minitest/autorun"
      require_relative "../app/order"
      class OrderTest < Minitest::Test
        def orders = [Order.new(%w[book])]
        def test_long
          assert_equal ["book"], orders.map(&:long)
          assert_equal ["book"], orders.map(&:long_apart)
        end
        def test_read
          assert_equal "book", orders.first.public_send(:read)
          assert_equal "book", orders.first.public_send(:read_apart)
        end
        def test_parse
          order = orders.first
          assert_equal ["x"], ["x"].map(&order.method(:parse))
          assert_equal ["x"], ["x"].map(&order.method(:parse_apart))
        end
        def test_title
          assert_equal ["book"], orders.map(&:title)
          assert_equal ["book"], orders.map(&:title_apart)
        end
        def test_plain = assert_equal("book", orders.first.plain)
      end
      class RowTest < Minitest::Test
        def test_all
          row = Row.new
          assert_equal "x", [row, 1].inject(:by_inject)
          assert_equal ["x"], [1].map(&row.method(:by_each_obj))
          assert_equal ["x"], [1].map(&Row.method(:call))
          %i[by_proc by_ensure by_modifier by_nested by_loop by_for by_while by_begin by_body].each { |name| assert_equal "x", row.public_send(name) }
          assert_equal "x", row.send(:by_send)
          name = :by_try
          assert_equal "x", row.__send__(name)
        end
      end
    RUBY
  }.freeze

  # What stands for Active Record: the readers are made in a string, in a
  # module of the class, and a record says in @new_record whether a row holds it.
  MODELS = {
    ".sigfactory/facts.json" => JSON.generate("models" => [
      { "name" => "Order", "attributes" => %w[id note code size kind lost own blank].map { { "name" => _1 } }, "aliases" => { "label" => "note" },
        "associations" => [{ "name" => "buyer", "macro" => "belongs_to", "foreign_key" => "buyer_id" }, { "name" => "lines", "macro" => "has_many", "ids" => "line_ids" }] },
      { "name" => "Rush", "attributes" => [{ "name" => "note" }] }
    ]),
    "app/order.rb" => <<~'RUBY',
      Held = Struct.new(:given) { def changed? = given }
      class Base
        def self.reads(names, **bodies)
          made = Module.new
          names.each { made.module_eval("def #{_1} = @attributes['#{_1}'].then { |held| Held === held ? @values['#{_1}'] : held }") }
          bodies.each { |name, body| made.module_eval("def #{name} = #{body}") }
          include made
        end
        def initialize(values = {}, saved: true, given: [])
          @values = values
          @attributes = values.to_h { |name, _| [name, Held.new(given.include?(name))] }
          @new_record = !saved
        end
      end
      class Order < Base
        reads(%w[id note code size kind own buyer lines line_ids blank], label: "note", lost: "raise(KeyError)")
        def own = super.to_s
      end
      class Rush < Order
        reads(%w[note])
      end
    RUBY
    "sig/sigfactory/order.rbs" => <<~RBS,
      class Order
        include ::Order::_Record
        def code: () -> ::Integer
        def size: () -> ::String?
        def kind: () -> ("a" | "b")
        def lost: () -> ::Integer
        def own: () -> ::String
        def buyer: () -> ::Order
        def lines: () -> ::Array[::Order]
        def line_ids: () -> ::Array[::Integer]
        def label: () -> ::String
      end
      interface ::Order::_Record
        def id: () -> ::Integer
        def note: () -> ::String
      end
      interface ::Order::_Unsaved
        def id: () -> ::Integer?
        def note: () -> ::String?
        def code: () -> ::Integer?
      end
      class Rush < Order
        def note: () -> ::Integer
      end
    RBS
    "test/order_test.rb" => <<~RUBY
      require "minitest/autorun"
      require_relative "../app/order"
      class OrderTest < Minitest::Test
        def test_all
          saved = Order.new({ "id" => 1, "note" => "x", "code" => nil, "size" => nil, "kind" => "c", "own" => 1, "buyer" => nil, "buyer_id" => nil, "lines" => [saved], "line_ids" => %w[1] }, given: %w[kind buyer_id])
          %i[id note code size kind own buyer lines line_ids].each { saved.public_send(_1) }
          assert_raises(KeyError) { saved.lost }
          Order.new({ "id" => nil, "note" => nil }, saved: false).then { [_1.id, _1.note] }
          Order.new({ "note" => nil }).label
          Rush.new({ "note" => "x" }).note
        end
      end
    RUBY
  }.freeze

  def run!(env, *command, chdir:)
    out, status = Open3.capture2e(env, RbConfig.ruby, *command, chdir: chdir)
    assert status.success?, out
    out
  end

  # Each place with what the report says of it.
  def places(app = APP, spoil: false, plan: nil)
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      app.each { |path, text| FileUtils.mkdir_p(File.dirname("#{root}/#{path}")) && File.write("#{root}/#{path}", text) }
      run!(spoil ? { "HELD_SPOIL" => "1" } : {}, "#{TOOLS}/plan.rb", root, "#{root}/plan.json", chdir: Dir.pwd)
      plan&.call(root)
      run!({ "HELD_PLAN" => "#{root}/plan.json", "HELD_OUT" => "#{root}/tally" }, "-r#{TOOLS}/watch.rb", "test/order_test.rb", chdir: root)
      @totals = run!({}, "#{TOOLS}/report.rb", "#{root}/plan.json", "#{root}/tally", "--places", "#{root}/places.tsv", chdir: root)
      assert_match(/ trouble: 0$/, @totals)
      @broke = File.read("#{root}/places.tsv")
      File.readlines("#{root}/places.tsv", chomp: true).to_h { |line| (said, by, _, id, _, _, never) = line.split("\t"); [id, [said, by, never.to_s]] }
    end
  end

  def test_a_wrong_type_breaks_and_a_true_one_holds
    said = places.transform_values(&:first)

    assert_equal ["parameter Order#pay place:0", "parameter Order#rows rest:0", "result Order#count", "result Order#find",
                  "result Order#safe", "result Order#tags"], said.select { _2 == "broke" }.keys.sort
    assert_equal ["parameter Order#initialize place:0", "parameter Order.make place:0", "result Order#note", "variable Order @note"],
                 said.select { _2 == "fake" }.keys.sort
    assert_equal({ "result Order#never" => "unreached", "result Order#boom" => "open", "result Order#none" => "partly" },
                 said.slice("result Order#never", "result Order#boom", "result Order#none"))
    # The overload that a call fits says which result may come, and a raise is what `bot` says.
    assert_equal %w[held held held], said.values_at("result Order#pick", "result Order#stop", "result Order.make")
    assert_match(/^tests run: 1; .* trouble: 0$/, @totals)
    refute_match(/Order/, @totals, "the totals name code")
  end

  def test_a_hand_written_type_is_apart_and_its_unseen_members_are_named
    assert_equal ["held", "hand", "::Integer nil"], places.fetch("result Order#wide")
  end

  def test_the_forms_that_hide_a_wrong_value
    said = places(EDGES)
    verdicts = said.group_by { |_, (verdict, *)| verdict }.transform_values { |rows| rows.map { _1[0].sub("result ", "") }.sort }

    assert_equal ["Early#bad", "Fakes#anon", "Fakes#named", "Lefts#go", "Lefts#outer", "Lefts#quiet", "Lists#few", "Lists#many", "Order#bad", "Order.other",
                  "parameter Fakes#mixed place:0", "parameter Lists#rest rest:0", "parameter Pair#join place:0", "parameter Pair#join place:1"], verdicts["broke"]
    assert_equal ["Lefts#deep", "Lefts#same", "Lefts#same_bot", "Lefts#through", "Pair#join", "Raises#never", "Raises#pay", "Raises#plain"], verdicts["open"]
    assert_equal ["Reader#size"], verdicts["partly"]
    assert_equal %w[broke held open partly], verdicts.keys.sort
    assert_equal "::Integer nil", said.fetch("result Members#nested").last
    assert_match(/^tests run: 2; .* trouble: 0$/, @totals)
  end

  def test_a_call_that_looks_harmless_is_not_held
    said = places(LOOKALIKES)
    verdicts = said.group_by { |_, (verdict, *)| verdict }.transform_values { |rows| rows.map { _1[0].sub("result ", "") }.sort }

    assert_equal ["Order#rescued", "parameter Order#lines place:0", "parameter Order#lines_key key:count", "parameter Order#required place:0"], verdicts["broke"]
    assert_equal ["parameter Order#arr place:0", "parameter Order#mixed place:0", "parameter Order#mixed place:1", "parameter Order#rec place:0",
                  "parameter Order#set place:0"], verdicts["fake"]
    assert_equal ["Order#by_library", "Order#halted", "Order#mixed", "Order#never", "Order#old_never", "Order#stop", "Order#stop_one"], verdicts["open"]
    assert_equal ["Order#each_item", "Reader#size", "Reader2#size", "Shop2#open"], verdicts["partly"]
    assert_equal ["unreached", ""], said.fetch("parameter Order#unused place:0").values_at(0, 2)
    assert_equal ["", ""], [said.fetch("result Order#hot"), said.fetch("result Order#cold")].map(&:last)
  end

  def test_what_is_in_doubt_is_not_held
    verdicts = places(DOUBTS).group_by { |_, (verdict, *)| verdict }.transform_values { |rows| rows.map { _1[0].sub("result ", "") }.sort }

    assert_equal ["Order#drop_plain", "Order#first_fit_apart", "Order#key_pick", "Order#key_pick_required", "Order#maybe_split", "Order#pick",
                  "Order#pick_required", "parameter Order#rec place:0", "parameter Order#rec_real place:0"], verdicts["broke"]
    assert_equal ["parameter Order#many rest:0", "parameter Order#many_one rest:0", "parameter Order#rec_int place:0", "parameter Order#rec_whole place:0"], verdicts["fake"]
    assert_equal ["Inside#seen", "Inside#size", "Order#drop", "Order#first_fit", "Order#maybe", "Order#two", "Outside#size"], verdicts["partly"]
    assert_equal ["Order#drop_alone", "Order#many"], verdicts["open"]
  end

  def test_a_reader_of_an_unset_variable_is_not_held
    verdicts = places(UNSET).group_by { |_, (verdict, *)| verdict }.transform_values { |rows| rows.map { _1[0].sub("result ", "") }.sort }

    assert_equal ["Order#after_body", "Order#after_default", "parameter Order#shifted_apart place:0", "variable DeskSet @size", "variable SwapStays @size"], verdicts["broke"]
    assert_equal ["Base#size", "Card#size", "CardTouched#size", "Cleared#size"], verdicts["partly"]
    assert_match(/had not set when a method of it ran: 8$/, @totals)
  end

  def test_a_reader_answers_for_its_own_variable_on_every_object
    verdicts = places(READERS).select { |id, _| id.start_with?("result ") && id.end_with?("#size") }.group_by { |_, (verdict, *)| verdict }.transform_values { |rows| rows.map { _1[0][/\S+(?=#)/] }.sort }

    assert_equal({ "partly" => %w[Card CardApart Node Twice TwiceApart], "broke" => %w[Late RenamedApart Sized SizedApart], "unreached" => %w[Renamed RenamedRight] }, verdicts)
  end

  def test_a_value_is_seen_before_the_method_that_replaces_it
    broke = places(REPLACED).select { |_, (verdict, *)| verdict == "broke" }.keys.map { _1.sub("result ", "") }.sort

    assert_equal ["Card#size", "CardApart#size", "Clean#size", "CleanApart#size", "Maker#bag", "Tree#look", "TreeApart#look",
                  *%w[Card CardApart Clean CleanApart Plain PlainApart].map { "variable #{_1} @size" }], broke
  end

  def test_the_run_goes_on_as_it_would_alone
    said = places(LATE).transform_values(&:first)

    assert_match(/^tests run: 3; /, @totals)
    assert_equal %w[held broke held], said.values_at("result Desk#rate", "result Shelf#give", "result Payment#label")
    assert_includes %w[held partly], said["result Poll#tick"]
    assert_equal %w[open open], said.values_at("result Poll#turns", "result Poll#wait")
  end

  def test_rare_runs_are_told_too
    said = places(RARE).transform_values(&:first)

    assert_match(/^tests run: 5; /, @totals)
    assert_equal %w[broke broke broke open], said.values_at("result Money.zero", "result Money.label", "result Order#total", "result Poll#turns")
  end

  # RSpec is no gem of this bundle, so its class of an example is stood in for.
  def test_an_example_of_rspec_is_named_by_its_place
    said = places({
      "app/order.rb" => "class Order\n  def total = 'x'\nend\n",
      "sig/sigfactory/order.rbs" => "class Order\n  def total: () -> ::Integer\nend\n",
      "test/order_test.rb" => <<~'RUBY'
        module RSpec
          module Core
            class Example
              def location = "./spec/order_spec.rb:3"
              def run(group, _reporter) = group.total
            end
          end
        end
        require_relative "../app/order"
        RSpec::Core::Example.new.run(Order.new, nil)
      RUBY
    })

    assert_match(/^tests run: 1; /, @totals)
    assert_equal "broke", said["result Order#total"][0]
    assert_match(%r{String x1 spec/order_spec.rb:3 }, @broke)
  end

  def test_a_wrong_nil_ahead_of_a_raise_stays
    said = places(AHEAD).transform_values(&:first)

    assert_equal %w[broke broke broke], said.values_at("result Order#rolled_back", "result Tree#root", "result Money.label")
  end

  def test_a_nil_that_may_stand_for_another_value_settles_nothing
    said = places(JUMPS).transform_values(&:first).select { |id, _| id.start_with?("result ") && !id.end_with?("#initialize") }
    broke = %w[Order#long_apart Order#read_apart Order#parse_apart Order#plain Row#by_send Row#by_try Row#by_while Row#by_body].map { "result #{_1}" }

    assert_equal broke.sort, said.select { _2 == "broke" }.keys.sort
    assert_equal ["result Order#title_apart"], said.select { _2 == "held" }.keys
    assert_equal ["open"], said.reject { %w[broke held].include?(_2) }.values.uniq
  end

  def test_with_every_type_wrong_each_place_a_value_settles_breaks
    kept = places(spoil: true).select { |_, (said, *)| %w[held partly].include?(said) }
    assert_empty kept
  end

  def test_a_reader_of_a_column_is_held_to_the_type_of_its_record
    said = places(MODELS).transform_values(&:first).select { |id, _| id.start_with?("column ", "association ") }

    assert_equal({
      "column Order#id saved" => "held", "column Order#id new" => "held",
      "column Order#note saved" => "broke", "column Order#note new" => "held",
      "column Order#code saved" => "broke", "column Order#code new" => "unreached",
      "column Order#size" => "held", "column Order#kind" => "broke", "column Order#lost" => "open",
      "column Order#label" => "broke", "column Order#blank" => "unreached",
      # A nil that code gave and no row holds is apart; another value is not.
      "association Order#buyer" => "assigned", "association Order#lines" => "broke", "association Order#line_ids" => "broke",
      "column Rush#note" => "broke"
    }, said)
  end

  # A template with the Ruby that its handler writes, which the checker reads
  # behind a header. The stub compiles as Action View does: it asks the handler
  # each time and makes a method of what it gives.
  TEMPLATE = {
    "app/order.rb" => <<~RUBY,
      module ActionView
        class Template
          attr_reader :identifier
          def initialize(identifier, handler) = (@identifier, @handler = identifier, handler)
          def render(view, ...) = (compile(view); view.template(...))

          private

          def compile(view) = view.instance_eval("def self.template(rows)\\n\#{@handler.call(self, File.read(@identifier))}\\nend")
        end
      end
      class View
        def initialize(note) = @note = note
        def tag(text) = "<\#{text}\#{yield if block_given?}>"
        def size = 1
      end
    RUBY
    "app/show.erb" => <<~'RUBY',
      out = [@note, size]
      rows.each { |row| out << tag(row) do row.upcase end }
      out << "never #{size.succ}" if defined?(size) && @note.nil?
      out << <<~TEXT
        #{tag @note}
      TEXT
      out
    RUBY
    "app/other.erb" => "[size]\n",
    "sig/sigfactory/view.rbs" => "class View\n  @note: ::String\nend\n",
    "test/order_test.rb" => <<~'RUBY'
      require "minitest/autorun"
      require_relative "../app/order"
      class OrderTest < Minitest::Test
        def test_all
          handler = ->(template, source) { template.identifier.end_with?("show.erb") ? "tag 7; #{source}" : source }
          root = File.expand_path("..", __dir__)
          given = ActionView::Template.new("#{root}/app/show.erb", handler).render(View.new("n"), [+"a", +"b"])
          assert_equal ["n", 1, "<aA>", "<bB>", "<n>\n"], given
          assert_equal [1], ActionView::Template.new("#{root}/app/other.erb", handler).render(View.new("n"), [])
        end
      end
    RUBY
  }.freeze

  # What the checker says of each value: its text, how many are in front of
  # it, what it is, and its type.
  VALUES = [
    ["@note", 0, "instance_variable_read", "::String"], ["size", 0, "call", "::String"], ["rows", 0, "local_read", "::Array[::String]"],
    ["tag(row)", 0, "call", "::String"], ["row", 2, "local_read", "::Integer"], ["@note", 1, "instance_variable_read", nil], ["row.upcase", 0, "call", "(::String | nil)"],
    ["size.succ", 0, "call", "::Integer"], ["tag @note", 0, "call", "self"], ["tag 7", 0, "call", "::Integer"]
  ].freeze

  def test_loaded_variables_leave_the_places_in_the_original_code
    require_relative "held_types/template_places"
    code = "\"é\"; @order.number"
    header = "class V; def template(); "
    read = Sigfactory::Templates::Read.new(path: "a.erb", checked: "a.erb.rb", text: "#{header}#{code}\nend; end\n", lines: 1, view: "V", start: header.bytesize, named: {})
    loaded = Sigfactory::Templates.with_locals(read, [], [], { "@order" => "::Order" })
    from = loaded.text.index("order_.number")
    values = [{ "kind" => "call", "start" => { "line" => 1, "column" => from },
                "end" => { "line" => 1, "column" => from + "order_.number".size }, "state" => "untyped" }]
    places = HeldTypes::TemplatePlaces.new(nil)
    places.add("a.erb", "<%= @order.number %>", loaded, code, values)
    assert_equal ["@order.number"], places.rows.map { _1["code"] }
    assert_equal [[code.byteindex("@"), code.bytesize, 0]], places.codes.fetch("a.erb").last
  end

  # Adds the templates to the plan, as template_places.rb does with what the checker says.
  MARK = <<~'RUBY'
    require "#{ARGV[0]}/template_places"
    root, values = ARGV[1], JSON.parse(ARGV[2])
    plan = JSON.parse(File.read("#{root}/plan.json"))
    places = HeldTypes::TemplatePlaces.new(HeldTypes::Shapes.new(HeldTypes.environment(root)))
    source = File.read("#{root}/app/show.erb")
    # What the handler writes by itself is no place, though the checker types it.
    code = "tag 7; #{source}"
    text = "class View; def template(rows); #{code}\nend; end\n"
    at = ->(offset) { front = text[0, offset]; { "line" => front.count("\n") + 1, "column" => front.length - (front.rindex("\n") || -1) - 1 } }
    said = values.map do |part, skipped, kind, type|
      from = text.index("def template(rows); ") + 20
      (skipped + 1).times { |n| from = text.index(/(?<![\w@])#{Regexp.escape(part)}(?!\w)/, n.zero? ? from : from + 1) }
      { "kind" => kind, "start" => at.(from), "end" => at.(from + part.length), "type" => type, "state" => type ? "typed" : "untyped" }
    end
    read = Sigfactory::Templates::Read.new(path: "app/show.erb", checked: "app/show.erb.rb", text: text, lines: code.lines.size, view: "View", start: "class View; def template(rows); ".bytesize, named: {})
    places.add("app/show.erb", source, read, code, said)
    File.write("#{root}/plan.json", JSON.generate(plan.merge("values" => places.rows, "templates" => places.codes)))
  RUBY

  def test_a_place_is_found_again_in_what_the_handler_makes_for_another_format
    require_relative "held_types/marks"
    marks = HeldTypes::Marks
    source = "é <%= a.b(c) do |d| %>\n    <%= d %>\n<% end %>"
    code = "html(begin; @out.append= a.b(c) do |d| \n    @out.append=( d ); end; end)"
    at = ->(text, part, from = 0) { text.b.index(part.b, from).then { [_1, _1 + part.bytesize] } }
    places = [[*at.(code, code[/a\.b.*? end/m]), 1], [*at.(code, "a", 24), 2], [*at.(code, "c"), 3], [*at.(code, "d", code.index("=( d")), 4]]

    assert_equal "html(begin; @out.append= $HELD_VALUES[1,self,($HELD_VALUES[2,self,(a)].b($HELD_VALUES[3,self,(c)]) do |d| \n    @out.append=( $HELD_VALUES[4,self,(d)] ); end)]; end)", marks.put(code, places)
    text = code.gsub("append=", "safe_expr_append=").sub("html", "é = text").sub("    ", "")
    assert_equal "é = text(begin; @out.safe_expr_append= $HELD_VALUES[1,self,($HELD_VALUES[2,self,(a)].b($HELD_VALUES[3,self,(c)]) do |d| \n@out.safe_expr_append=( $HELD_VALUES[4,self,(d)] ); end)]; end)",
                 marks.put(text, marks.moved(code, places, text, source))
    assert_nil marks.moved(code, places, code.sub("=( d )", "=( a.b(c) )"), source)
  end

  # As scarp gives the ends: a place whose end is another one is not found, and
  # the plan then lacks it.
  def test_a_call_ends_ahead_of_its_block_and_behind_what_an_operator_is_put_on
    require_relative "held_types/marks"
    ends = lambda do |code|
      node = Prism.parse(code).value.statements.body.first
      code.byteslice(0, HeldTypes::Marks.ending(node).end_offset)
    end

    assert_equal ["!a.b(1)", "not a", "-a", "a - b", "a.b(1)", "a.b 1", "a.b", "a[1]", "a.map(&:b)", "a.map &:b"],
                 ["!a.b(1)", "not a", "-a", "a - b", "a.b(1) { c }", "a.b 1 do c end", "a.b { c }", "a[1]", "a.map(&:b)", "a.map &:b"].map(&ends)
  end

  def test_a_value_in_a_template_is_held_to_the_type_the_checker_reads_there
    mark = ->(root) { run!({}, "-e", MARK, TOOLS, root, JSON.generate(VALUES), chdir: Dir.pwd) }
    said = places(TEMPLATE, plan: mark).select { |_, (_, by, _)| by == "template" }.transform_values(&:first)

    assert_equal({
      "app/show.erb:1 @note" => "held", "app/show.erb:1 size" => "broke", "app/show.erb:2 rows" => "held",
      "app/show.erb:2 tag(row)" => "held", "app/show.erb:2 row" => "broke", "app/show.erb:2 row.upcase" => "held",
      # A branch that does not run says nothing.
      "app/show.erb:3 @note" => "reached", "app/show.erb:3 size.succ" => "unreached", "app/show.erb:5 tag @note" => "broke"
    }, said)
    # The template that the plan did not read keeps its own code and is named.
    assert_match(/calls of defs that are no place: 1 \(1 defs\)/, @totals)
    assert_match(/^call typed +2 +0 +2 +0 +0 +1 +0 +5$/, @totals)
    assert_match(/^instance_variable_read untyped +0 +0 +0 +0 +0 +0 +1 +1$/, @totals)
    refute_match(/show/, @totals, "the totals name code")
  end
end
