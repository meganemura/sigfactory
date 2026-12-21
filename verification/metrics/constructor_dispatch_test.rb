# frozen_string_literal: true

require "minitest/autorun"
require_relative "constructor_writes"

class ConstructorDispatchTest < Minitest::Test
  SOURCE = <<~RUBY
    class Base
      def initialize(arg)
        @base = arg
        setup
      end
      private def setup
        @other = nil
      end
    end
    class Child < Base
      def initialize(arg)
        @field = "ready"
        super
      end
    end
  RUBY

  def test_reader
    reader = ConstructorWrites.new
    assert_equal({disjoint_writes: 1}, ConstructorParent.count([SOURCE], dispatch: reader))
    assert_equal({overlap: 1}, ConstructorParent.count([SOURCE.sub("@other", "@field")], dispatch: reader))
    override = SOURCE.sub("class Child < Base", "class Child < Base; private def setup; @seen = @field; end")
    assert_equal({override: 1}, ConstructorParent.count([override], dispatch: reader))
    assert_equal({"child+read": 1}, ConstructorParent.count([override], dispatch: ConstructorDispatch))
    assert_equal({overwrite: 1}, ConstructorParent.count([SOURCE.sub("@other", "@base")], dispatch: reader))
    assert_equal({binding: 1}, ConstructorParent.count([SOURCE.sub("initialize(arg)", "initialize(arg, extra)")], dispatch: reader))
    reader.verify
  end

  def test_dispatch_changes_observation
    scope = Module.new
    scope.module_eval(SOURCE)
    early = scope.const_get(:Child)
    late = Class.new(scope.const_get(:Base)) do
      def initialize(arg)
        super
        @field = "ready"
      end
    end
    snapshot = lambda do |klass|
      obj = klass.new(7)
      obj.instance_variables.to_h { [_1, obj.instance_variable_get(_1)] }
    end
    token = Object.new
    [early, late].each { |k| assert_same token, k.new(token).instance_variable_get(:@base) }
    assert_equal snapshot.call(early), snapshot.call(late)
    [early,late].each do |klass|
      klass.class_eval do
        private def setup
          @seen = @field
        end
      end
    end
    assert_equal "ready", snapshot.call(early).fetch(:@seen)
    assert_nil snapshot.call(late).fetch(:@seen)
  end
end
