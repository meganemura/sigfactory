# frozen_string_literal: true

require "minitest/autorun"
require_relative "constructor"
require "rbs/test"

class ConstructorTest < Minitest::Test
  SOURCE = <<~RUBY
    class Parent
      def initialize(a, b)
        @pair = [a, b]
      end
    end
    class Child < Parent
      def initialize(x, y = x)
        super
      end
    end
  RUBY

  def signature(x, y, a, b)
    <<~RBS
      class Parent
        def initialize: (#{a} a, #{b} b) -> void
      end
      class Child < Parent
        def initialize: (#{x} x, ?#{y} y) -> void
      end
    RBS
  end

  def test_rbs_and_real_parent_bindings
    env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
    checker = RBS::Test::TypeCheck.new(self_class: Object, builder: RBS::DefinitionBuilder.new(env: env),
                                      sample_size: 5, unchecked_classes: [])
    scope = Module.new
    scope.module_eval(SOURCE)
    child = scope.const_get(:Child, false)
    values = ["ruby", 42, true, false, nil]
    calls = values.flat_map { |x| [[x]] + values.map { |y| [x, y] } }
    [
      [%w[String String String String], {}],
      [%w[String String? String String], { supplied: [:nil] }],
      [%w[String? String String? String], { omitted: [:nil] }],
      [%w[String Integer String Integer], { omitted: [:str] }],
      [%w[Integer String String String], { first: [:int], omitted: [:int] }],
      [%w[bool bool? bool bool?], {}],
      [["::String", "Integer", "String", "(String | Integer)"], {}],
      [%w[String? nil String? String?], {}]
    ].each do |types, expected|
      rbs = signature(*types)
      result = Constructor.check(SOURCE, rbs)
      assert_equal expected, result[:failures], rbs
      x, y, a, b = Constructor.project(SOURCE, rbs)
      allowed = calls.select { |args| checker.value(args[0], x) && (args.length == 1 || checker.value(args[1], y)) }
      refute_empty allowed
      violations = allowed.reject do |args|
        left, right = child.new(*args).instance_variable_get(:@pair)
        checker.value(left, a) && checker.value(right, b)
      end
      assert_equal violations.empty?, result[:status] == "verified", rbs
      assert_equal [["ruby", nil]], violations if types == %w[String String? String String]
      assert_equal [[nil]], violations if types == %w[String? String String? String]
    end
  end

  def test_unsupported
    rbs = signature(*%w[String String String String])
    ["super()", "super(y, x)", "return", "x = nil; super"].each do |expr|
      assert_raises(Constructor::Unsupported) { Constructor.project(SOURCE.sub("super", expr), rbs) }
    end
    ["y = nil", "y = x.to_s", "y = other"].each do |param|
      assert_raises(Constructor::Unsupported) { Constructor.project(SOURCE.sub("y = x", param), rbs) }
    end
    ["untyped", "Array[String]", "Object"].each do |type|
      assert_raises(Constructor::Unsupported) { Constructor.certificate(Constructor.project(SOURCE, rbs.sub("String", type))) }
    end
    ["String y", "?String y, ?String extra", "?String y, k: String"].each do |arg|
      assert_raises(Constructor::Unsupported) { Constructor.project(SOURCE, rbs.sub("?String y", arg)) }
    end
    assert_raises(Constructor::Unsupported) { Constructor.project(SOURCE, rbs.sub("< Parent", "< Other")) }
    assert_raises(Constructor::Unsupported) { Constructor.project(SOURCE, rbs.sub("void", "void | () -> void")) }
  end
end
