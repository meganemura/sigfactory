# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "exception_results"

class ExceptionResultsTest < Minitest::Test
  def trial(expr,late:Set.new,override:false,paid:[])
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb","class Shop\n def run; #{expr}; end\nend")
      path = "/runbox/app/app/shop.rb"
      methods = {"run"=>[path,2,"run"]}
      methods["raise"] = [path,9,"raise"] if override
      shop = {"class"=>true,"objects"=>%w[Shop Kernel],"methods"=>methods}
      kernel = {"methods"=>{"raise"=>0,"fail"=>0}}
      scan = Chain::ExceptionResults.new({"modules"=>{"Shop"=>shop,"Kernel"=>kernel},"constants"=>["Shop"]},late).index(dir,nil)
      g = Chain::Graph.new
      id = "m:::Shop#run"
      ids = [id,"v:::Shop@cache"]
      ids.each { |k| g.add(k,:outside,stop: :call_result) }
      model = Chain::ProductBaseline.new([g,ids,[],[],[]],ids.to_h { |k| [k,[:untyped,nil]] })
      scan.apply(model).replay(paid)[id]&.types
    end
  end

  def test_guards
    assert_equal Set["::Integer"],trial("return 1 if ok; raise; unknown")
    assert_equal Set["nil","::Integer"],trial("if flag; return; else; fail if bad; 1; end")
    assert_nil trial("raise")
    assert_nil trial("if ok; raise; else; 1; end",override:true)
    assert_nil trial("if ok; raise; else; 1; end",late:Set[["Kernel","raise"]])
    assert_nil trial("if ok; other.raise; else; 1; end")
  end

  def test_handlers
    assert_equal Set["::String"],trial("raise; rescue; 'ok'")
    assert_equal Set["::String","::Integer"],trial("raise if bad; unknown; rescue; 'ok'; else; 1; ensure; false")
    assert_equal Set["::Integer"],trial("return unknown; ensure; return 1")
    assert_equal Set["nil","::Integer"],trial("raise if bad; 1; ensure; return nil if flag")
    assert_nil trial("raise if bad; 1; rescue; unknown")
    assert_nil trial("raise if bad; 1; rescue; retry")
  end

  def test_memo_requires_storage
    expr = "@cache ||= external; rescue; raise"
    field = "v:::Shop@cache"
    assert_equal Set[[:decision,field]],trial(expr,paid:[field])
    assert_nil trial(expr)
    assert_nil trial(expr,paid:[field],override:true)
  end
end
