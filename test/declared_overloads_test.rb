# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/checker/declared_overloads"

class DeclaredOverloadsTest < Minitest::Test
  SIG = <<~RBS
    module Shop
      class Order
        attr_accessor note: String
        def initialize: (untyped total) -> void
        def total: (untyped) -> Integer
        def pick: (Integer) -> String | (Symbol) -> Integer
        def held: (Integer) -> String | () -> Integer
        def same: (Integer) -> String | (Symbol) -> String
        def each: () { (Integer) -> void } -> self | () -> Integer
        def feed: (String) { (String) -> void } -> void | (Float) { (Float) -> void } -> void
        def hand: (String) { (Integer) -> void } -> void | (Float) { (Integer) -> void } -> void
        def lend: (String, ^(String) -> void) -> void | (Float, ^(Float) -> void) -> void
        def more: (Integer) -> String | ...
        def twice: (Integer) -> String
        def made: [T] (T) -> T | (Integer) -> String
        def self.open: (untyped) -> Order
        def self?.both: (untyped) -> Order
        alias chosen pick
        alias whole total
        alias lost elsewhere
      end
    end
    class Shop::Order
      def twice: () -> String
      def apart: (untyped) -> Integer
    end
  RBS

  def agree?(name, positionals: 1, block: false)
    shape = Sigfactory::Overloads::Call.new(positionals: positionals, splat: false, keywords: [], keyword_splat: false, block: block, loose: 0)
    (@overloads ||= Sigfactory::DeclaredOverloads.new.read("shop.rbs" => SIG)).agree?(["::Shop::Order#{name}"], [shape])
  end

  def test_a_method_whose_reachable_overloads_give_one_type
    %w[#total #same #held #whole #apart .new .open .both #both #note=].each { assert agree?(_1), _1 }
    assert agree?("#note", positionals: 0)
    # The block may keep what it gets, so what it gets counts too.
    refute agree?("#feed", block: true)
    assert agree?("#hand", block: true)
    refute agree?("#lend", positionals: 2)
    assert agree?("#each", positionals: 0, block: true)
  end

  def test_a_method_that_may_give_another_type_or_is_not_settled
    # `...` and a second declaration leave overloads elsewhere.
    %w[#pick #chosen #made #more #twice #lost #missing .missing].each { refute agree?(_1), _1 }
    refute Sigfactory::DeclaredOverloads.new.agree?([], [])
  end

  # A text is parsed once a call names a class that it declares, however
  # the declaration is written.
  def test_a_declaration_is_found_in_every_form
    text = <<~RBS
      # What a base gives its class
      class Plain
        def x: () -> Integer
      end
      class # why
        # and why again
        ::Outer::Commented
        def x: () -> Integer
      end
      module Outer module Joined[T]: Plain def x: () -> Integer end interface _Asked[T] def x: () -> Integer end end
      class Outer::Below<Plain def x: () -> Integer end
      class::Outer::Compact def x: () -> Integer end
      module::Outer::Short def x: () -> Integer end
      interface::Outer::_Brief def x: () -> Integer end
    RBS
    overloads = Sigfactory::DeclaredOverloads.new.read("a.rbs" => text)
    %w[::Plain#x ::Outer::Commented#x ::Outer::Joined#x ::Outer::_Asked#x ::Outer::Below#x ::Outer::Compact#x ::Outer::Short#x ::Outer::_Brief#x].each do |name|
      assert_equal ["Integer"], overloads.of(name)&.map(&:returns), name
    end
  end

  def test_a_changed_text_is_read_again
    overloads = Sigfactory::DeclaredOverloads.new.read("a.rbs" => "class A\n  def x: () -> Integer\nend\n", "b.rbs" => "class B\nend\n")
    assert_equal ["Integer"], overloads.of("::A#x")&.map(&:returns)
    overloads.read("a.rbs" => "class A\n  def x: () -> String\nend\n", "b.rbs" => "class B\nend\n")
    assert_equal ["String"], overloads.of("::A#x")&.map(&:returns)
    assert_nil overloads.read("b.rbs" => "class B\nend\n").of("::A#x")
  end
end
