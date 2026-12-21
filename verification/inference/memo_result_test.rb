# frozen_string_literal: true

require_relative "../../test/test_helper"
require_relative "../../lib/sigfactory/stats"
require_relative "memo_result"

class MemoResultTest < Minitest::Test
  SOURCE = <<~RUBY
    class MemoBox
      def title
        @title ||= "text"
      end
      def write
        @title = 1
      end
      def flag
        @flag ||= false
      end
    end
  RUBY

  def generate(mode)
    before = ENV["SIGFACTORY_IVAR_MEMO"]
    ENV["SIGFACTORY_IVAR_MEMO"] = mode
    Dir.mktmpdir do |root|
      Shop.copy(root)
      File.write("#{root}/config/sigfactory.rb", "Sigfactory.types_from_bodies = true\n", mode: "a")
      File.write("#{root}/app/services/memo_box.rb", SOURCE)
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      File.read("#{root}/sig/sigfactory/memo_box.rbs")
    end
  ensure
    ENV["SIGFACTORY_IVAR_MEMO"] = before
  end

  def test_switch_to_emitted_return
    off, on = %w[0 1].map { generate(_1) }
    coverage = [off, on].map { Sigfactory::Stats.type_coverage({ "memo_box.rb" => SOURCE }, [_1]) }
    assert_equal [[1, 3], [3, 3]], coverage.map { [_1.typed, _1.total] }
    rows = %i[title flag].map { MemoResult.row(SOURCE, on, _1) }
    MemoResult.verify(rows)
    narrowed = on.sub(/(def title: .* -> )\(.*\)/, '\1::String')
    refute_equal on, narrowed
    assert_raises(ArgumentError) { MemoResult.row(SOURCE, narrowed, :title) }
    assert_raises(ArgumentError) { MemoResult.row(SOURCE.sub('"text"', "helper"), on, :title) }
    assert_raises(ArgumentError) { MemoResult.row(SOURCE.sub("@title ||=", "return 1; @title ||="), on, :title) }
    error = assert_raises(RuntimeError) { MemoResult.verify([[%i[int str], [:str], [:str]]]) }
    assert_match(/Lean rejected/, error.message)
  end
end
