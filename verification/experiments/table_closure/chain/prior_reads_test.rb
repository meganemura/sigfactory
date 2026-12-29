# frozen_string_literal: true

require "minitest/autorun"
require_relative "prior_reads"

class PriorReadsTest < Minitest::Test
  def test_prior_statement
    {"x.a; x.b"=>true,"x.a if ready; x.b"=>false,"x&.a; x.b"=>false,"x.b; x.a"=>false}.each do |body,result|
      node = Prism.parse("def read(x); #{body}; end").value.statements.body.first
      call = Chain::SharedReads.index(node).keys.find { |n| n.name == :b }
      assert_equal result,Chain::PriorReads.prior(node,call)
    end
  end
end
