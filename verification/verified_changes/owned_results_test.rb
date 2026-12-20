# frozen_string_literal: true

require "minitest/autorun"
require_relative "discover"

class OwnedResultsTest < Minitest::Test
  SOURCE = <<~'CODE'
    # frozen_string_literal: true
    module Names
      VALID = /[a-z]+/
    end
    class Example
      include Names
      def trim(t)
        t.to_s.strip.gsub(/[.,;:!]*$/, "").upcase
      end
      def pattern
        VALID.to_s.gsub(/(\?-mix:|\(|\))/, "")
      end
      def miss(t)
        t.to_s.strip.gsub(/[.,;:!]+$/, "")
      end
      def aliasing(t)
        t.to_s.gsub(/[.,;:!]*$/, "")
      end
    end
  CODE

  def scan(code)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      path = "#{root}/app/example.rb"
      File.write(path, code)
      result = VerifiedChanges.report([root]).first[:apps].first
      assert_equal code, File.read(path)
      result
    end
  end

  def test_replay_only_owned_hits
    result = scan(SOURCE)
    assert_equal 4, result[:calls]
    assert_equal({ no_match_proof: 1, unresolved_result: 1 }, result[:skipped])
    assert_equal %i[trim pattern], result[:candidates].map { _1[:method] }
    code = SOURCE.b
    result[:candidates].reverse_each { |row| code.insert(row[:edit][:byte_offset], "!") }
    before, after = [SOURCE, code].map do |src|
      space = Module.new
      space.module_eval(src)
      space.const_get(:Example).new
    end
    assert_equal before.pattern, after.pattern
    ["", "a", "!", "x.\ny,", "abc\n", "日本語", nil].each do |s|
      assert_equal before.trim(s), after.trim(s)
    end
  end

  def test_stale_regexp_and_pattern
    result = scan(SOURCE.sub("/[a-z]+/", '"abc"').sub("*$", "+$"))
    assert_empty result[:candidates]
    assert_equal 2, result[:skipped][:unresolved_result]
    assert_equal 2, result[:skipped][:no_match_proof]
  end

  def test_normal_core_results
    ["", "x", "  x ", "日本語", "x" * 1024].each do |source|
      s = source.freeze
      original = s.dup
      re = Regexp.new(Regexp.escape(s))
      operations = [
        -> { s.strip }, -> { re.to_s }, -> { [s].join("_") },
        -> { s[0, s.length] }, -> { s.delete_suffix("z") }, -> { s.gsub(/z/, "") }
      ]
      operations.each do |op|
        a, b = op.call, op.call
        assert_instance_of String, a
        refute_same s, a
        refute_same b, a
        refute_predicate a, :frozen?
        a << "!"
        assert_equal original, s
        assert_equal b, op.call
      end
      assert_same s, s.to_s
    end
  end
end
