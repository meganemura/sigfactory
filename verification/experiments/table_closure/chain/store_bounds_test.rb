# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "store_bounds"

class StoreBoundsTest < Minitest::Test
  FIELD = "v:::Shop@stock"
  METHOD = "m:::Shop#stock"
  def scan(body,extra: "",line: 2)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb","class Shop\ndef stock\n#{body}\nend\n#{extra}\nend")
      methods = {"stock"=>["/runbox/app/app/shop.rb",line,"stock"]}
      info = {"class"=>true,"objects"=>["Shop"],"methods"=>methods}
      scan = Chain::StoreBounds.new({"modules"=>{"Shop"=>info},"constants"=>["Shop"]},Set.new)
      graph = Chain::Graph.new
      ids = [FIELD,METHOD]
      ids.each { |id| graph.add(id,:outside,stop: :unavailable) }
      model = Chain::ProductBaseline.new([graph,ids,[],[],[]],ids.to_h { |id| [id,[:untyped,nil]] })
      result = scan.index(root).apply(model)
      [scan.audit[FIELD],result]
    end
  end

  def test_return_and_coverage_both_required
    ["@stock = fetch","@stock ||= fetch"].each do |body|
      rows,model = scan(body)
      assert_equal [[:tail,METHOD]],rows
      gate = "review:storage:#{FIELD}"
      assert_empty model.replay([METHOD])
      assert_empty model.replay([gate])
      assert_equal Set["nil",[:decision,METHOD]],model.replay([gate,METHOD]).fetch(FIELD).types
    end
  end

  def test_normal_completion_only
    assert_equal :rhs,scan("@stock = fetch; true").first
    assert_equal :rhs,scan("begin; @stock = fetch; ensure; return true; end").first
    assert_equal :rhs,scan("@stock = other; @stock = fetch").first
    assert_equal :definition,scan("@stock = fetch",line: 3).first
    assert_equal :writer,scan("@stock = fetch",extra:"attr_writer :stock").first
    assert_equal :dynamic,scan("@stock = fetch",extra:"def set(k); instance_variable_set(k,1); end").first
    assert_equal :scope,scan("@stock = fetch",extra:"def set; each { @stock = 1 }; end").first
  end
end
