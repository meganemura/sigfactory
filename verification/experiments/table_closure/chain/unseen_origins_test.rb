# frozen_string_literal: true

require "minitest/autorun"
require_relative "unseen_origins"

class UnseenOriginsTest < Minitest::Test
  def status(body)
    scan = Chain::UnseenOrigins.new
    tree = Prism.parse("class Shop; def run; #{body}; end; end").value
    scan.scan(tree)
    call = ResponseRoute.nodes(tree).grep(Prism::CallNode).find { |n| n.name == :sell }
    scan.evidence(call.arguments.arguments.first,scan.contexts[call],Set.new)
  end

  def test_unconditional_prior_write_only
    assert_equal :assigned,status("x = 1; sell(x)")
    assert_equal :local,status("x = 1 if ok; sell(x)")
    assert_equal :local,status("x = 1; x = nil; sell(x)")
    assert_equal :outside,status("x = 1; items.each { sell(x) }")
    assert_equal :constructor,status("sell(Item.new)")
  end
end
