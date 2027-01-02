# frozen_string_literal: true

require "test_helper"

# Tests for Sigfactory::LoopMethods: expanding class-body loops over literal
# symbol arrays that call `define_method` into explicit defs, and refusing
# every form where the generated methods cannot be proved sound from text.
class LoopMethodsTest < Minitest::Test
  PROBLEM = <<~RUBY
    class Order
      def initialize(state) = @state = state

      [:open, :paid].each do |name|
        define_method(:"\#{name}?") { @state == name }
      end

      def done = paid?
    end
  RUBY

  def test_expands_literal_symbol_array_loop
    found = Sigfactory::LoopMethods.of({ "lib/order.rb" => PROBLEM })

    assert_equal <<~RUBY, found["lib/order.rb"]
      class Order
        def initialize(state) = @state = state

        [:open, :paid].each do |name|
          "_".to_sym
        end; def open?; @state == :open; end; def paid?; @state == :paid; end

        def done = paid?
      end
    RUBY
    assert_equal PROBLEM.lines.size, found["lib/order.rb"].lines.size
  end

  def test_expands_multiple_definers_and_string_interpolation_name
    source = <<~RUBY
      class Order
        def initialize(state) = @state = state

        [:open, :paid].each do |name|
          define_method("\#{name}?") { @state == name }
          define_method("\#{name}!") { @state = name }
        end

        def done = paid?
      end
    RUBY

    found = Sigfactory::LoopMethods.of({ "lib/order.rb" => source })
    assert_includes found["lib/order.rb"], "def open?; @state == :open; end"
    assert_includes found["lib/order.rb"], "def open!; @state = :open; end"
    assert_includes found["lib/order.rb"], "def paid?; @state == :paid; end"
    assert_includes found["lib/order.rb"], "def paid!; @state = :paid; end"
    assert_equal source.lines.size, found["lib/order.rb"].lines.size
  end

  def test_handles_block_parameters_and_shadowing_and_return
    source = <<~RUBY
      class Order
        [:open, :paid].each do |name|
          define_method(:"\#{name}?") { |name| return name if name; false }
        end

        def done = paid?(1)
      end
    RUBY

    found = Sigfactory::LoopMethods.of({ "lib/order.rb" => source })
    assert_includes found["lib/order.rb"], "def open?(name) return name if name; false; end"
    assert_includes found["lib/order.rb"], "def paid?(name) return name if name; false; end"
  end

  def test_refuses_unsafe_or_unsettled_loops
    cases = {
      "string elements" => <<~RUBY,
        class Order
          ["open", "paid"].each do |name|
            define_method(:"\#{name}?") { name }
          end
          def done = paid?
        end
      RUBY
      "mixed elements" => <<~RUBY,
        class Order
          [:open, "paid"].each do |name|
            define_method(:"\#{name}?") { name }
          end
          def done = paid?
        end
      RUBY
      "variable array mutated" => <<~RUBY,
        class Order
          names = [:open]
          names.each do |name|
            names << :paid if name == :open
            define_method(:"\#{name}?") { @state == name }
          end
          def done = paid?
        end
      RUBY
      "constant array" => <<~RUBY,
        class Order
          NAMES = [:open, :paid].freeze
          NAMES.each do |name|
            define_method(:"\#{name}?") { @state == name }
          end
          def done = paid?
        end
      RUBY
      "empty array" => <<~RUBY,
        class Order
          [].each do |name|
            define_method(:"\#{name}?") { @state == name }
          end
          def done = 1
        end
      RUBY
      "duplicate element name" => <<~RUBY,
        class Order
          [:open, :open].each do |name|
            define_method(:"\#{name}?") { @state == name }
          end
          def done = open?
        end
      RUBY
      "colliding fixed method name" => <<~RUBY,
        class Order
          [:open, :paid].each do |name|
            define_method(:paid?) { @state == name }
          end
          def done = paid?
        end
      RUBY
      "outer local read" => <<~RUBY,
        class Order
          target = :paid
          [:open, :paid].each do |name|
            define_method(:"\#{name}?") { @state == target }
          end
          def done = paid?
        end
      RUBY
      "extra statement in loop body" => <<~RUBY,
        class Order
          [:open, :paid].each do |name|
            define_method(:"\#{name}?") { @state == name }
            puts name
          end
          def done = paid?
        end
      RUBY
      "last statement in class body" => <<~RUBY,
        class Order
          def initialize(state) = @state = state
          [:open, :paid].each do |name|
            define_method(:"\#{name}?") { @state == name }
          end
        end
      RUBY
      "redefined by def later" => <<~RUBY,
        class Order
          [:open, :paid].each do |name|
            define_method(:"\#{name}?") { @state == name }
          end
          def paid? = 1
          def done = paid?
        end
      RUBY
      "redefined by define_method later" => <<~RUBY,
        class Order
          [:open, :paid].each do |name|
            define_method(:"\#{name}?") { @state == name }
          end
          define_method(:paid?) { 1 }
          def done = paid?
        end
      RUBY
      "redefined outside class" => <<~RUBY,
        class Order
          [:open, :paid].each do |name|
            define_method(:"\#{name}?") { @state == name }
          end
          def done = paid?
        end
        Order.define_method(:paid?) { 1 }
      RUBY
      "redefined by class_eval outside" => <<~RUBY,
        class Order
          [:open, :paid].each do |name|
            define_method(:"\#{name}?") { @state == name }
          end
          def done = paid?
        end
        Order.class_eval { def paid? = 1 }
      RUBY
      "prepended inside class" => <<~RUBY,
        module M
          def paid? = 1
        end
        class Order
          prepend M
          [:open, :paid].each do |name|
            define_method(:"\#{name}?") { @state == name }
          end
          def done = paid?
        end
      RUBY
      "prepended outside class" => <<~RUBY,
        module M
          def paid? = 1
        end
        class Order
          [:open, :paid].each do |name|
            define_method(:"\#{name}?") { @state == name }
          end
          def done = paid?
        end
        Order.prepend(M)
      RUBY
      "unknown prepend" => <<~RUBY,
        class Order
          prepend UnknownMod
          [:open, :paid].each do |name|
            define_method(:"\#{name}?") { @state == name }
          end
          def done = paid?
        end
      RUBY
      "alias_method override" => <<~RUBY,
        class Order
          def other = 1
          [:open, :paid].each do |name|
            define_method(:"\#{name}?") { @state == name }
          end
          alias_method :paid?, :other
          def done = paid?
        end
      RUBY
      "array each overridden" => <<~RUBY,
        class Array
          def each = self
        end
        class Order
          [:open, :paid].each do |name|
            define_method(:"\#{name}?") { @state == name }
          end
          def done = paid?
        end
      RUBY
      "module define_method overridden" => <<~RUBY,
        class Module
          def define_method(*, &); end
        end
        class Order
          [:open, :paid].each do |name|
            define_method(:"\#{name}?") { @state == name }
          end
          def done = paid?
        end
      RUBY
      "constant inside block" => <<~RUBY,
        class Order
          FLAG = true
          [:open, :paid].each do |name|
            define_method(:"\#{name}?") { FLAG }
          end
          def done = paid?
        end
      RUBY
      "block with multiple parameters" => <<~RUBY,
        class Order
          [:open, :paid].each do |name, other|
            define_method(:"\#{name}?") { @state == other }
          end
          def done = paid?
        end
      RUBY
      "computed send outside" => <<~RUBY
        class Order
          [:open, :paid].each do |name|
            define_method(:"\#{name}?") { @state == name }
          end
          def done = paid?
        end
        def patch(m) = Order.send(m, :paid?) { 1 }
      RUBY
    }

    cases.each do |why, source|
      assert_empty Sigfactory::LoopMethods.of({ "lib/order.rb" => source }), why
    end
  end

  def test_refuses_when_other_file_redefines_or_prepends
    other_cases = {
      "reopened def" => "class Order\n  def paid? = 1\nend\n",
      "external define_method" => "Order.define_method(:paid?) { 1 }\n",
      "external prepend" => "module Extra\n  def paid? = 1\nend\nOrder.prepend(Extra)\n"
    }

    other_cases.each do |why, other|
      texts = { "lib/order.rb" => PROBLEM, "lib/patch.rb" => other }
      assert_empty Sigfactory::LoopMethods.of(texts), why
    end
  end

  def test_refuses_when_unread_file_computes_or_mentions_target
    texts = { "lib/order.rb" => PROBLEM, "lib/broken.rb" => "def broken(=\n  Order.send(:define_method)\n" }
    assert_empty Sigfactory::LoopMethods.of(texts)

    texts2 = { "lib/order.rb" => PROBLEM, "lib/broken.rb" => "def broken(=\n  paid?\n" }
    assert_empty Sigfactory::LoopMethods.of(texts2)
  end
end
