# frozen_string_literal: true

require "minitest/autorun"
require_relative "yielding_contexts"

class YieldingContextsTest < Minitest::Test
  def infer(wrapper,body = "take(1)",late = Set.new)
    source = "class Shop\n def take(x); x; end\n #{wrapper}\n def run; wrap { #{body} }; end\nend"
    tree = Prism.parse(source)
    assert tree.success?
    methods = %w[take wrap run].each_with_index.to_h { |m,i| [m,["/runbox/app/shop.rb",i+2,m]] }
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
    scan = Chain::YieldingContexts.new({"constants"=>["Shop"],"modules"=>mods},late)
    graph = Chain::Graph.new
    id = "p:::Shop#take(x)"
    graph.add(id,:pass,stop: :no_visible_call)
    scan.apply([graph],tree.value,[[6,"/shop.rb",0]],nil)
    scan.facts[id]
  end

  def test_direct
    assert_equal Set["::Integer"],infer("def wrap; yield; end")
    assert_nil infer("def wrap; yield; end","other { take(1) }")
    assert_nil infer("def wrap; yield; end","take(1)",Set[["Shop","wrap"]])
    assert_nil infer("def wrap; yield; end","take(self)")
  end

  def test_escaping
    assert_nil infer("def wrap(&b); yield; other.instance_exec(&b); end")
    assert_nil infer("def wrap; yield; super; end")
    assert_nil infer("def wrap; eval(code); yield; end")
  end
end
