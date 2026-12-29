# frozen_string_literal: true

require "minitest/autorun"
require_relative "normal_arms"

class NormalArmsTest < Minitest::Test
  def tags(text)
    Chain::NormalArms.tags(Prism.parse(text).value.statements)
  end

  def test_short_circuit_and_nil
    assert_equal Set["nil","false","::String"],tags('item && "yes"')
    assert_equal Set[:unknown,"false"],tags("item || false")
    assert_equal Set["::Integer"],tags("0 || item")
    assert_equal Set["nil","::Symbol"],tags(":ok if item")
    assert_equal Set["false"],tags("false && item")
  end
end
