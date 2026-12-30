# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "branch_completion"

class BranchCompletionTest < Minitest::Test
  def trial(expr,late:Set.new)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def run; #{expr}; end
          def other; flag ? cost(1) : tax(2); end
        end
      SRC
      names = %w[run other]
      methods = names.each_with_index.to_h { |n,i| [n,["/runbox/app/app/shop.rb",i+2,n]] }
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods.merge("cost"=>0,"tax"=>0)}}
      scan = Chain::BranchCompletion.new({"modules"=>mods,"constants"=>["Shop"]},late).index(root,nil)
      graph = Chain::Graph.new
      ids = names.map { |n| "m:::Shop##{n}" }
      ids.each { |id| graph.add(id,:outside,stop: :call_result) }
      scan.cohort = ids.to_set
      model = scan.apply(Chain::ProductBaseline.new([graph,ids,[],[],[]],ids.to_h { |k| [k,[:untyped,nil]] }))
      fees = model.prices.keys-ids
      fees.each { |fee| assert_nil model.replay(fees-[fee])[ids.first] }
      model.replay(fees)[ids.first]
    end
  end

  def test_exits
    assert_equal 2,trial("if flag; x=cost(1); else; x=tax(2); end; x").decisions.size
    assert_includes trial("x=(other_flag ? cost(1) : tax(1)) if flag; x").types,"nil"
    assert_equal 2,trial("return cost(1) if flag; tax(1)").decisions.size
    assert_includes trial("return if flag; cost(1) rescue tax(1)").types,"nil"
    assert_includes trial("case flag; when 1; cost(1); when 2; tax(1); end").types,"nil"
    assert_nil trial("flag ? cost(1) : tax(1)",late:Set[["Shop","tax"]])
    assert_nil trial("flag ? cost(1) : missing")
    assert_nil trial("begin; flag ? cost(1) : tax(1); ensure; return 4; end")
    assert_nil trial("cost(1)")
  end
end
