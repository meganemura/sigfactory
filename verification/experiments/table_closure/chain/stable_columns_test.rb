# frozen_string_literal: true

require "minitest/autorun"
require_relative "stable_columns"

class StableColumnsTest < Minitest::Test
  def mapping(signature,arguments)
    parsed = Prism.parse("def buy(#{signature}); end; buy(#{arguments})")
    assert parsed.success?
    body,call = parsed.value.statements.body
    scan = Chain::StableColumns.new({"modules"=>{},"constants"=>[]},Set.new)
    scan.instance_variable_set(:@trace,[])
    scan.instance_variable_set(:@evidence,Set.new)
    scan.columns(body.parameters,call).transform_values { |kind,expr| [kind,expr.slice] }
  end

  def test_post
    columns = mapping("x,y=2,*items,last","1,*other,3")
    assert_equal({x:[:actual,"1"],last:[:actual,"3"]},columns)
    assert_empty mapping("x,y=2,*items,last","*other")
    assert_equal({last:[:actual,"3"]},mapping("x,y=2,last","*other,3"))
  end

  def test_keywords
    columns = mapping("x,*items,last,tag: 1","*other,3,tag: 4")
    assert_equal [:actual,"4"],columns[:tag]
    assert_equal [:actual,"3"],columns[:last]
    assert_equal [:default,"1"],mapping("*items,last,tag: 1","*other,3")[:tag]
    assert_empty mapping("*items,last,tag: 1","*other")
    assert_equal [:actual,"1"],mapping("*items,last","*a,*b,1")[:last]
    assert_equal [:actual,"2"],mapping("tag: 1","**kw,tag: 2")[:tag]
    assert_empty mapping("tag: 1","tag: 2,**kw")
  end
end
