# frozen_string_literal: true

require "minitest/autorun"
require_relative "result_context"

class ResultContextTest < Minitest::Test
  def test_context
    lines = ["import ResultContext", "open Sigfactory.ResultContext"]
    {
      "insert_all" => :method,
      "if ok; insert_all; end" => :method,
      "unless ok; nil; else; insert_all; end" => :method,
      "return insert_all; other" => :method,
      "insert_all; return other" => :discarded,
      "if ok; insert_all; end; other" => :discarded,
      "items.each { insert_all if ok }; other" => :block,
      "items.map { return insert_all }" => :unknown,
      "if insert_all; other; end" => :unknown,
      "wrap(insert_all)" => :unknown,
      "return insert_all, other" => :unknown,
      "insert_all.rows" => :unknown
    }.each do |body, expected|
      assert_equal [expected], ResultContext.scan("def example; #{body}; end", lines), body
    end
    SelectorReplay.verify(lines)
  end

  def test_ruby_completion
    # Same block result, different consumers.
    assert_equal [1], [1].each { :inserted }
    assert_equal [:inserted], [1].map { :inserted }
    assert_equal :inserted, early
    assert_equal :later, normal
  end

  def early
    return :inserted
    :later
  end

  def normal
    :inserted
    :later
  end
end
