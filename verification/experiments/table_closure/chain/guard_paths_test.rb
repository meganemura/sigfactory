# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "guard_paths"

class GuardPathsTest < Minitest::Test
  def trial(expr,seed:nil,source:"yield 1",late:Set.new)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb",<<~SRC)
        class Shop
          def run(flag); #{expr}; end
          def give; #{source}; end
        end
      SRC
      path = "/runbox/app/app/shop.rb"
      methods = {"run"=>[path,2,"run"],"give"=>[path,3,"give"]}
      shop = {"class"=>true,"objects"=>%w[Shop Kernel],"methods"=>methods}
      kernel = {"methods"=>{"tap"=>["<internal:kernel>",89,"tap"],"then"=>["<internal:kernel>",121,"then"]}}
      scan = Chain::GuardPaths.new({"modules"=>{"Shop"=>shop,"Kernel"=>kernel},"constants"=>["Shop"]},late).index(dir,nil)
      graph = Chain::Graph.new
      id = "m:::Shop#run"
      ids = [id,"m:::Shop#give"]
      ids.each { |k| graph.add(k,:outside,stop: :call_result) }
      inv = ids.to_h { |k| [k,[:untyped,nil]] }
      scan.cohort = Set[id]
      if seed
        ids << "p:::Shop#run(flag)"
        inv[ids.last] = [:typed,seed]
        graph.add(ids.last,:outside,stop: :outside)
      end
      model = Chain::ProductBaseline.new([graph,ids,[],[],[]],inv)
      scan.apply(model).replay([])[id]&.types
    end
  end

  def test_pruning
    assert_equal Set["::Integer"],trial("flag ? 1 : opaque",seed:"::Integer")
    assert_equal Set["::Integer"],trial("flag || 1",seed:"nil")
    assert_equal Set["::Integer"],trial("a = false; a ? opaque : 1")
    assert_equal Set["::Integer","::String"],trial("return 1 if flag; case; when flag then opaque; else 'ok'; end")
    assert_nil trial("return 1 if flag; flag = give; flag ? opaque : 2")
    assert_nil trial("flag ? 1 : opaque",seed:"bool")
    assert_nil trial("return 1 if give; give ? opaque : 2")
    assert_nil trial("flag = give; flag ? 1 : opaque",seed:"::Integer")
    assert_nil trial("flag = false if give; flag ? 1 : opaque",seed:"::Integer")
    assert_equal Set["::Integer"],trial("flag && opaque; flag ? opaque : 1",seed:"false")
    assert_nil trial("binding; flag ? 1 : opaque",seed:"::String")
  end
end
