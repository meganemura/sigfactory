# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "paid_origins"

class PaidOriginsTest < Minitest::Test
  def test_root_withdrawal
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def run(x); x; end
          def start; run(1); end
          def reset; @price = 1; true; end
        end
      SRC
      methods = %w[run start reset].map.with_index { |name,i| [name,["/runbox/app/app/shop.rb",i+2,name]] }.to_h
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
      scan = Chain::PaidOrigins.new({"modules"=>mods,"constants"=>mods.keys},Set.new,root,nil)
      graph = Chain::Graph.new
      run,x,price = ids = %w[m:::Shop#run p:::Shop#run(x) v:::Shop@price]
      ids.each { |id| graph.add(id,:outside,stop: :call_result) }
      model = Chain::ProductBaseline.new([graph,ids,[],[],[]],ids.to_h { |id| [id,[:untyped,nil]] })
      copy = scan.apply(model,ids.to_set)
      assert_equal Set[run],scan.replaceable
      assert_equal Set[x],scan.dependencies.fetch(run).last
      assert_equal Set[[:decision,x]],copy.replay([x])[run].types
      assert_nil copy.replay([run,x])[run]
      fees = copy.prices.select { |_,v| v==:review }.keys
      assert_equal 2,fees.size
      assert_equal Set["::Integer","nil"],copy.replay(fees)[price].types
      assert_equal Set["::Integer"],copy.replay(fees)[x].types
    end
  end

  def test_cycle_cannot_fund_itself
    g = Chain::Graph.new
    a,b = ids = %w[m:::Shop#a m:::Shop#b]
    g.add(a,:return,source:b)
    g.add(b,:return,source:a)
    m = Chain::ProductBaseline.new([g,ids,[],[],[]],ids.to_h { |id| [id,[:untyped,nil]] })
    assert_equal [ids.to_set,Set.new],Chain::PaidOrigins.trace(m,a,Set[a])
    assert_empty Chain::PaidOrigins.withdraw(m,Set[a],[a])
    assert_empty m.replay([])
  end
end
