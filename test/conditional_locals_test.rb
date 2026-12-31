# frozen_string_literal: true

require "test_helper"

class ConditionalLocalsTest < Minitest::Test
  SOURCE = <<~'APP'
    class Basket
      def twice
        @memo ||= (found = "pear")
        found
      end
      def never
        @none &&= (found = "pear")
        found
      end
      def kept
        found = 7
        @backup ||= (found = "pear")
        found
      end
      def bad
        @bad ||= (found = "pear")
        found.upcase
      end
      def inside
        @direct ||= begin
          found = "pear"
          found.upcase
        end
      end
      def in_block
        found = 42
        1.times do
          @block ||= (found = "a")
        end
        found
      end
      def rescued
        found = 42
        begin
          @rescued ||= (found = "a")
        rescue
          found = :error
        end
        found
      end
      def first
        in_block.upcase
      end
      def second
        rescued.upcase
      end
      def before_block
        value = 7
        @m ||= (value = "a")
        1.times { value = 8 }
        value
      end
      def before_rescue
        value = 7
        @n ||= (value = "a")
        begin
          value = 8
        rescue
          value = :error
        end
        value
      end
      def before_conditional
        value = 7
        @conditional ||= (value = "a")
        1.times { value &&= 8 }
        value
      end
      def later_conditional = before_conditional.upcase
      def later_block = before_block.upcase
      def later_rescue = before_rescue.upcase
      def reset
        @reset = nil
        @reset ||= (value = "a")
        value.upcase
      end
      def enabled
        @enabled = 1
        @enabled &&= (value = "a")
        value.upcase
      end
      def nested
        value = 5
        @nested ||= (value = (1.times { value = 8 }; "a"))
        value
      end
      def nested_caller = nested.upcase
      def fallback
        value = false
        @fallback ||= (value = "a")
        value || "b"
      end
      def fallback_caller = fallback.upcase
      def default_value(unused = (@default = nil))
        @default ||= (value = "a")
        value
      end
      def default_caller = default_value.upcase
      def direct
        found = "pear"
        found.upcase
      end
    end
  APP

  def test_a_skipped_write_can_leave_nil_or_the_previous_value
    klass = Module.new.tap { _1.module_eval(SOURCE) }.const_get(:Basket)
    basket = klass.new
    assert_equal ["pear", nil], [basket.twice, basket.twice]
    assert_nil basket.never
    assert_equal ["pear", 7], [basket.kept, basket.kept]
    assert_equal "PEAR", basket.bad
    assert_raises(NoMethodError) { basket.bad }
    assert_equal "A", basket.first
    assert_raises(NoMethodError) { basket.first }
    assert_equal "A", basket.second
    assert_raises(NoMethodError) { basket.second }
    assert_raises(NoMethodError) { basket.later_conditional }
    assert_raises(NoMethodError) { basket.later_block }
    assert_raises(NoMethodError) { basket.later_rescue }
    assert_equal "A", basket.reset
    assert_equal "A", basket.enabled
    assert_equal "A", basket.nested_caller
    assert_raises(NoMethodError) { basket.nested_caller }
    assert_equal ["A", "B"], [basket.fallback_caller, basket.fallback_caller]
    assert_equal "A", basket.default_caller

    Dir.mktmpdir do |root|
      FileUtils.mkdir_p([File.join(root, "lib"), File.join(root, "config")])
      File.write(File.join(root, "basket.gemspec"), 'Gem::Specification.new { |s| s.name = "basket"; s.version = "1" }')
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      File.write(File.join(root, "lib/basket.rb"), SOURCE)
      %w[init rbs].each do |command|
        status, out, err = Shop.sigfactory(root, command)
        assert_equal 0, status, out + err
      end
      signatures = Dir[File.join(root, "sig/sigfactory/**/*.rbs")].map { File.read(_1) }.join
      %w[twice never].each { |name| assert_match(/def #{name}: .* -> \(::String \| nil\)/, signatures) }
      assert_match(/def kept: .* -> \(::Integer \| ::String\)/, signatures)
      refute_match(/%a\{pure\} def twice:/, signatures)
      %w[inside direct].each { |name| assert_match(/def #{name}: .* -> ::String$/, signatures) }
      _, output, err = Shop.sigfactory(root, "check", "--no-baseline")
      errors = output.scan(/^lib\/basket\.rb:(\d+):/).flatten.map { SOURCE.lines.fetch(_1.to_i - 1).strip }
      assert_equal %w[found.upcase in_block.upcase rescued.upcase before_conditional.upcase before_block.upcase before_rescue.upcase nested.upcase], errors.map { _1.split.last }, output + err
      assert_includes output, "upcase"
      assert_equal SOURCE, File.read(File.join(root, "lib/basket.rb"))
    end
  end

  def test_earlier_guards_and_writes_can_force_the_assignment
    {
      "||" => ['@m, x = nil, 1', 'return "x" if @m', '@m &&= nil', '(@m = nil)', 'return "x" if defined?(@m)',
               '@m = nil if @m', '@m &&= false', '@n = @m = nil', '@m, = [false]'],
      "&&" => ['@m, x = 1, 2', 'return "x" unless @m', '@m ||= true', '@m ||= 1', '(@m = 1)', '@m, = [true]']
    }.each do |op, guards|
      guards.each do |guard|
        source = "def get\n#{guard}\n@m #{op}= (v = 'a')\nv\nend"
        assert_equal source, Sigfactory::Project.conditional_locals(source)
        instance = Object.new
        instance.singleton_class.class_eval(source)
        2.times { assert_kind_of String, instance.get }
      end
    end
  end

  def test_an_initializer_can_force_the_write
    text = <<~'APP'
      class Store
        def initialize
          @ready = true
        end
        def get
          @ready &&= (value = "a")
          value
        end
      end
    APP
    assert_equal text, Sigfactory::Project.conditional_locals(text)
    store = Module.new.tap { _1.module_eval(text) }.const_get(:Store).new
    assert_equal ["a", "a"], [store.get, store.get]
  end

  def test_expression_contexts_stay_intact
    line = '@x ||= (item = "pear")'
    ["defined?(\n#{line}\n)", "false && #{line}", "#{line}; item", "#{line} if yes", "@x ||= (item = 1; item)"].each do |text|
      method = "def read\n#{text}\nend"
      assert_equal method, Sigfactory::Project.conditional_locals(method)
    end
  end
end
