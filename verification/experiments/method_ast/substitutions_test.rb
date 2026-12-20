# frozen_string_literal: true

require "minitest/autorun"
require_relative "substitutions"

class SubstitutionsTest < Minitest::Test
  METHODS = <<~'CODE'
    # frozen_string_literal: true
    def slug(x, y)
      "#{x}-fixed-#{y}".gsub(/[^a-zA-Z0-9_]/, "-")
    end
    def label(x, y)
      "名前:#{x}:#{y}".gsub(":", " => ")
    end
    def strip_numbers(x, y)
      "#{x}12#{y}".gsub(/[0-9]/, "")
    end
    def suffix(x, y)
      "#{x}#{y}項".gsub("項", "件")
    end
    def replace_letter(x, y)
      "a#{x}#{y}".gsub(/a/, "aa")
    end
  CODE

  def changed(code)
    code.gsub(".gsub(", ".gsub!(")
  end

  def test_batch_and_runtime
    report = Substitutions.compare(METHODS, changed(METHODS))
    assert report[:verified]
    assert_equal [45, 58, 49, 38917, 97], report[:sites].map { _1[:match_codepoint] }
    original, candidate = [METHODS, changed(METHODS)].map do |code|
      Class.new { class_eval(code) }.new
    end
    report[:sites].each do |row|
      [nil, "", "a/_", "0:項", "A\n🚀"].repeated_permutation(2) do |args|
        result = candidate.public_send(row[:method], *args)
        assert_instance_of String, result
        assert_equal original.public_send(row[:method], *args), result
      end
    end
  end

  def test_mixed
    source = METHODS + <<~'CODE'
      def miss(x)
        "#{x}a".gsub(/[0-9]/, "0")
      end
      def frozen
        "abc".gsub("a", "x")
      end
      def shared(x)
        x.gsub("a", "x")
      end
      def flags(x)
        "#{x}a".gsub(/a/i, "x")
      end
      def reference(x)
        "#{x}a".gsub(/a/, '\&')
      end
    CODE
    report = Substitutions.compare(source, changed(source))
    refute report[:verified]
    assert_equal [:verified_change] * 5 + [:match_not_guaranteed] + [:unsupported] * 4,
                 report[:sites].map { _1[:status] }
  end

  def test_only_selected_calls
    report = Substitutions.compare(METHODS, METHODS.sub('.gsub("項"', '.gsub!("項"'))
    assert_equal [:suffix], report[:sites].map { _1[:method] }
    assert_raises(Substitutions::Unsupported) { Substitutions.compare(METHODS, METHODS) }
    assert_raises(Substitutions::Unsupported) { Substitutions.compare(METHODS, changed(METHODS) + "# extra") }
  end
end
