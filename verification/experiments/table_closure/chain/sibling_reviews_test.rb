# frozen_string_literal: true

require "minitest/autorun"
require_relative "sibling_reviews"

class SiblingReviewsTest < Minitest::Test
  def trial(expr,extra:false)
    tree = Prism.parse("class Shop; def run(a,b); #{expr}; end; def buy(x,y); end; end")
    assert tree.success?
    scan = Chain::SiblingReviews.new
    scan.scan(tree.value)
    graph = Chain::Graph.new
    src = %w[a b].map { |v| "p:::Shop#run(#{v})" }
    dst = %w[x y].map { |v| "p:::Shop#buy(#{v})" }
    dst.zip(src).each do |id,from|
      graph.add(from,:outside,stop: :outside)
      graph.add(id,:pass,source:from,requires:%i[dispatch all_calls lexical_binding])
    end
    graph.add(dst.first,:pass,source:src.first,requires:%i[dispatch all_calls]) if extra
    ids = src+dst
    model = scan.apply(Chain::ProductBaseline.new([graph,ids,[],[],[]],ids.to_h { |id| [id,[:untyped,nil]] }))
    fees = dst.map { |id| model.graph.rows[id].last.source }.uniq
    if fees.one?
      dst.each_with_index do |id,i|
        assert_nil model.replay(src)[id]
        assert_nil model.replay(fees+[src[1-i]])[id]
        assert_equal Set[[:decision,src[i]]],model.replay(fees+src)[id].types
      end
    end
    fees.size
  end

  def test_shared_dispatch
    assert_equal 1,trial("buy(a,b)")
    assert_equal 1,trial("each { buy(a,b) }")
    assert_equal 2,trial("each { |a| buy(a,b) }")
    assert_equal 2,trial("a = b; buy(a,b)")
    assert_equal 2,trial("buy(a,b); buy(a,b)")
    assert_equal 2,trial("buy(b,a)")
    assert_equal 2,trial("buy(a,b)",extra:true)
    assert_equal 2,trial("binding; buy(a,b)")
  end
end
