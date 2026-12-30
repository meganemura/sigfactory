# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "assignment_results"

class AssignmentResultsTest < Minitest::Test
  def trial(expr,late:Set.new)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb",<<~SRC)
        class Shop
          def run; #{expr}; end
          def []=(k,v); false; end
          def [](k); 'old'; end
          def item; 'old'; end
        end
      SRC
      methods = %w[run []= [] item].each_with_index.to_h { |n,i| [n,["/runbox/app/app/shop.rb",2+i,n]] }
      shop = {"class"=>true,"objects"=>["Shop"],"methods"=>methods}
      scan = Chain::AssignmentResults.new({"modules"=>{"Shop"=>shop},"constants"=>["Shop"]},late).index(dir,nil)
      graph = Chain::Graph.new
      id = "m:::Shop#run"
      inv = {id=>[:untyped,nil],"v:::Shop@cache"=>[:typed,"::Integer"]}
      inv.each_key { |k| graph.add(k,:outside,stop: :outside) }
      model = Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv)
      scan.apply(model).replay([])[id]&.types
    end
  end

  def test_expression
    assert_equal Set["::Integer"],trial("self[0] = 1")
    assert_equal Set["false"],trial("x = self.[]=(0,1); x")
    assert_equal Set["::Integer","nil"],trial("unknown&.item = 1")
    assert_equal Set["::String","::Integer"],trial("self.item ||= 1")
    assert_equal Set["::String","::Integer"],trial("self[0] ||= 1")
    assert_nil trial("self[0] ||= 1",late:Set[["Shop","[]"]])
    assert_equal Set["nil","false","::Integer"],trial("self.item &&= 1")
    assert_nil trial("self.item = unknown")
  end

  def test_local_bound
    assert_equal Set["::Integer"],trial("x = unknown; @cache = x; x")
    assert_equal Set["::Integer"],trial("x = @cache = unknown; x")
    assert_nil trial("x = unknown; @cache = x; x = external; x")
    assert_nil trial("x = unknown; each { x = external }; @cache = x; x")
    assert_equal Set["::String"],trial("x = unknown; x = 'last'; x")
    assert_equal Set["::Integer","::String"],trial("x = flag ? 1 : 'first'; x ||= 'last'")
  end
end
