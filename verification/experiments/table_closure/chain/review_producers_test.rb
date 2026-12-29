# frozen_string_literal: true

require "minitest/autorun"
require_relative "review_producers"

class ReviewProducersTest < Minitest::Test
  def details(text)
    scan = Chain::ReviewProducers.new
    scan.instance_variable_set(:@roots,{1=>Prism.parse(text).value.statements.body.first})
    scan.instance_variable_set(:@contexts,{1=>["::Shop",false,"run"]})
    table = {"Shop"=>{"objects"=>["Shop"],"methods"=>{"items"=>0}}}
    scan.details(1,table)
  end

  def test_syntax_and_owner_are_separate
    assert_equal [:block,:opaque], details("items { work }")
    assert_equal [:block,:constructor], details("Shop.new { work }")
    assert_equal [:missing,:missing], details("missing")
  end
end
