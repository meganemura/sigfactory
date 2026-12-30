# frozen_string_literal: true

require "minitest/autorun"
require_relative "receiver_arms"

class ReceiverArmsTest < Minitest::Test
  def heads(source)
    tree = Prism.parse(source)
    assert tree.success?
    catch(:unknown) do
      Chain::ReceiverArms.expand(tree.value.statements.body.first) do |node,head|
        throw :unknown unless head
        [head]
      end
    end
  end

  def test_join
    assert_equal %w[::Array ::Hash],heads("(flag ? [] : {})")
    assert_equal %w[::Array nil],heads("if flag; []; end")
    assert_nil heads("flag ? [] : external")
    assert_nil heads("unless flag; external; else; {}; end")
  end

  def test_short_circuit
    assert_equal ["::Hash"],heads("nil || {}")
    assert_equal ["::Array"],heads("[] || external")
    assert_equal %w[nil false ::Range],heads("x && (1..3)")
    assert_nil heads("x || []")
    assert_nil heads("true && external")
  end
end
