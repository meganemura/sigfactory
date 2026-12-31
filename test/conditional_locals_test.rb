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
      assert_equal ["17"], output.scan(/^lib\/basket\.rb:(\d+):/).flatten, output + err
      assert_includes output, "upcase"
      assert_equal SOURCE, File.read(File.join(root, "lib/basket.rb"))
    end
  end

  def test_expression_contexts_stay_intact
    line = '@x ||= (item = "pear")'
    ["defined?(\n#{line}\n)", "false && #{line}", "#{line}; item", "#{line} if yes", "@x ||= (item = 1; item)"].each do |text|
      assert_equal text, Sigfactory::Project.conditional_locals(text)
    end
  end
end
