# frozen_string_literal: true

require "minitest/autorun"
require_relative "abrupt_ceiling"

class AbruptCeilingTest < Minitest::Test
  def shape(text)
    Chain::AbruptCeiling.shape(Prism.parse(text).value)
  end

  def test_recovery_is_separate
    assert_equal :recovery,shape("raise rescue nil")
    assert_equal :recovery,shape("begin; fail; ensure; cleanup; end")
    assert_equal :ordinary,shape("raise unless ok")
    assert_nil shape("work")
  end
end
