# frozen_string_literal: true

require "minitest/autorun"
require_relative "case_strings"

class CaseStringsTest < Minitest::Test
  def check(body)
    tree = Prism.parse("class Shop; def price; #{body}; end; end").value
    graph = Chain::Graph.new
    id = "m:::Shop#price"
    graph.add(id,:return,stop: :expression,requires: [:body_identity])
    copy = Chain::CaseStrings.extend_row([graph],tree).first
    assert_equal :expression,graph.rows[id].first.stop
    assert_equal [:body_identity],copy.rows[id].first.requires
    copy.rows[id].first.literal
  end

  def test_total_string_cases
    assert_equal "::String",check('case rate; when 1 then "a"; else "b"; end')
    assert_nil check('case rate; when 1 then "a"; end')
    assert_nil check('case rate; when 1 then "a"; else 1; end')
    assert_nil check('case rate; when 1 then return 2; "a"; else "b"; end')
    assert_nil check('case rate; when 1 then "a"; else; end')
  end
end
