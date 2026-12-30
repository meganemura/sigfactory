# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "component_results"

class ComponentResultsTest < Minitest::Test
  OUT = "m:::Shop#run"
  ARG = "p:::Shop#run(x)"
  def trial(body,producer: "nil",params: "",late:Set.new,paid:[])
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      file = "/runbox/app/app/shop.rb"
      File.write("#{dir}/app/shop.rb","class Shop\n def run(x); #{body}; end\n def data#{params}; #{producer}; end\nend")
      methods = {"run"=>[file,2,"run"],"data"=>[file,3,"data"]}
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
      %w[Array Hash].each do |owner|
        methods = %w[[] []= fetch dig at first last].to_h { |msg| [msg,0] }
        mods[owner] = {"class"=>true,"objects"=>[owner],"methods"=>methods}
      end
      scan = Chain::ComponentResults.new({"modules"=>mods,"constants"=>mods.keys},late).index(dir,nil)
      graph = Chain::Graph.new
      [OUT,ARG].each { |id| graph.add(id,:outside,stop: :unknown) }
      model = Chain::ProductBaseline.new([graph,[OUT,ARG],[],[],[]],{OUT=>[:untyped,nil],ARG=>[:untyped,nil]})
      scan.apply(model).replay(paid)[OUT]&.types
    end
  end

  def test_demand
    assert_equal Set["::Integer"],trial("{noise: unknown, id: 2}[:id]")
    assert_equal Set["::String"],trial("[unknown, 'a'].at(-1)")
    assert_equal Set["nil"],trial("[unknown][3]")
    assert_equal Set["::Integer"],trial("{a: [unknown, 1]}.dig(:a, 1)")
    assert_equal Set["::Integer"],trial("{a: unknown}.fetch(:b, 1)")
    assert_equal Set[[:decision,ARG]],trial("[unknown,x].last",paid:[ARG])
    assert_nil trial("[unknown,x].last")
    assert_nil trial("[1,unknown].last")
    assert_nil trial("{a: 1, **unknown}[:a]")
    assert_nil trial("[1].first",late:Set[["Array","first"]])
    assert_nil trial("return unknown if x; [1].first")
  end

  def test_aliases
    assert_equal Set["::String"],trial("h={id: 1}; b=h; b[:id]='ok'; h[:id]")
    assert_nil trial("h={id: 1}; b=h; b[x]='bad'; h[:id]")
    assert_nil trial("h={id: 1}; mutate(h); h[:id]")
    assert_nil trial("h={id: 1}; h.fetch(:id, mutate(h))")
  end

  def test_invocation_only
    opts = {params:"(h)",producer:"h[:id]"}
    assert_equal Set["::Integer"],trial("data({id: 1, other: unknown})",**opts)
    assert_nil trial("data({id: unknown, other: 1})",**opts)
    assert_nil trial("data({id: 1})",**opts,late:Set[["Shop","data"]])
    assert_nil trial("data({id: 1})",params:"(h)",producer:"mutate(h); h[:id]")
  end

  def test_producer
    assert_equal Set["::Integer"],trial("data[:count]",producer:"{noise: unknown, count: 5}")
    assert_equal Set["::String"],trial("a,b=data; b",producer:"[unknown,'ok']")
    assert_nil trial("data[:count]",producer:"return other if unknown; {count: 1}")
    assert_nil trial("data[:count]",producer:"{count: 1}",late:Set[["Shop","data"]])
  end
end
