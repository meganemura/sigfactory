# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "shared_results"

class SharedResultsTest < Minitest::Test
  A = "m:::Shop#first"
  B = "m:::Shop#second"
  TOKEN = 'external:[["::Base",false,"quote"],null]'

  def trial(ids:[A,B],first:"quote(1)",second:"quote(2)",late:Set.new,existing:false,pinned:true)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb","class Shop < Base\n def first; #{first}; end\n def second(value); #{second}; end\nend")
      file = "#{root}/base.rb"
      File.write(file,"class Base\n def quote(x); unknown(x); end\nend")
      pins = Object.new
      pins.define_singleton_method(:pinned_source) { |_| pinned ? [root,file] : :opaque }
      path = "/runbox/app/app/shop.rb"
      methods = {"first"=>[path,2,"first"],"second"=>[path,3,"second"]}
      mods = {"Shop"=>{"class"=>true,"objects"=>%w[Shop Base],"methods"=>methods},
        "Base"=>{"class"=>true,"objects"=>["Base"],"methods"=>{"quote"=>["/runbox/gems/base.rb",2,"quote"]}}}
      scan = Chain::SharedResults.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,pins)
      graph = Chain::Graph.new
      ids.each { |id| graph.add(id,:outside,stop: :call_result) }
      graph.add(TOKEN,:external,stop: :outside) if existing
      model = Chain::ProductBaseline.new([graph,ids,existing ? [TOKEN] : [],[],[]],
        ids.to_h { |id| [id,[:untyped,nil]] })
      scan.apply(model)
    end
  end

  def test_joint_contract
    m = trial
    assert_empty m.replay([])
    assert_equal :external,m.prices.fetch(TOKEN)
    assert_equal [A,B],m.replay([TOKEN]).keys
    assert_equal Set[[:decision,TOKEN]],m.replay([TOKEN])[A].types
    assert_equal [A],trial(existing:true,second:"nil").replay([TOKEN]).keys
  end

  def test_field_and_input_keep_reviews
    field = "v:::Shop@price"
    input = "p:::Shop#second(value)"
    m = trial(ids:[field,input],first:"@price=quote(1); second(quote(2))",second:"nil")
    assert_equal :external,m.prices[TOKEN]
    assert_empty m.replay([TOKEN])
    reviews = m.prices.select { |_,k| k==:review }.keys
    assert_equal 2,reviews.size
    values = m.replay(reviews+[TOKEN])
    assert_equal Set[[:decision,TOKEN],"nil"],values.fetch(field).types
    assert_equal Set[[:decision,TOKEN]],values.fetch(input).types
  end

  def test_no_shared_bound
    [trial(second:"nil"),trial(late:Set[["Shop","quote"]]),trial(pinned:false),
     trial(second:"quote(2) { break 3 }"),trial(first:"quote(1).itself")].each do |m|
      refute m.prices.key?(TOKEN)
      assert_empty m.replay([])
    end
  end
end
