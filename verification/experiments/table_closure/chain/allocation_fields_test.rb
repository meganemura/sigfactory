# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "allocation_fields"

class AllocationFieldsTest < Minitest::Test
  ID = "v:::Shop@cost"
  def trial(init,writer:"def set; @cost = ::Box.new(1).value; end",late:Set.new,read:"@value",ctor:0)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb",<<~SRC)
        class Shop
          #{writer}
        end
        class Box
          def initialize(x); #{init}; end
          def value; #{read}; end
        end
      SRC
      path = "/runbox/app/app/shop.rb"
      mods = {
        "Object"=>{"methods"=>{}},
        "Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{writer.split[1].chomp(";")=>[path,2,writer.split[1].chomp(";")]}},
        "Box"=>{"class"=>true,"objects"=>["Box"],"itself"=>["Class"],"methods"=>{
          "initialize"=>[path,5,"initialize"],"value"=>[path,6,"value"]}},
        "Class"=>{"methods"=>{"new"=>ctor}}
      }
      scan = Chain::AllocationFields.new({"modules"=>mods,"constants"=>mods.keys},late).index(dir,nil)
      graph = Chain::Graph.new
      graph.add(ID,:outside,stop: :outside)
      model = scan.apply(Chain::ProductBaseline.new([graph,[ID],[],[],[]],{ID=>[:untyped,nil]}))
      assert_empty model.replay([])
      model.replay(model.prices.select { |_,v| v==:review }.keys)[ID]&.types
    end
  end

  def test_fresh
    assert_equal Set["::Integer","nil"],trial("@a=x; y=@a; @value=y")
    assert_equal Set["::String","nil"],trial("@value=x; @value='new'")
  end

  def test_init_transfer
    assert_equal Set["::Integer","nil"],trial("",writer:"def initialize; @base=1; @cost=@base; end")
    assert_nil trial("",writer:"def initialize; @base=1; publish(self); @cost=@base; end")
  end

  def test_escape
    assert_nil trial("@value=x; publish(self)")
    assert_nil trial("@value=x if x")
    assert_nil trial("@value=x",late:Set[["Box","initialize"]])
    assert_nil trial("@value=x",read:"other")
    assert_nil trial("@value=x",ctor:1)
  end
end
