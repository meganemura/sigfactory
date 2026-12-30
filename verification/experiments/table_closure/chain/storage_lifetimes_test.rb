# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "storage_lifetimes"

class StorageLifetimesTest < Minitest::Test
  def trial(expr,writer,extra:"")
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb",<<~SRC)
        class Shop
          def copy; #{expr}; end
          def reset; #{writer}; end
          #{extra}
        end
      SRC
      path = "/runbox/app/app/shop.rb"
      methods = {"copy"=>[path,2,"copy"],"reset"=>[path,3,"reset"],"base"=>[path,4,"base"]}
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
      scan = Chain::StorageLifetimes.new({"modules"=>mods,"constants"=>mods.keys},Set.new).index(dir,nil)
      graph = Chain::Graph.new
      id = "v:::Shop@price"
      graph.add(id,:outside,stop: :outside)
      model = scan.apply(Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]}))
      fees = model.prices.select { |_,v| v==:review }.keys
      proof = model.replay(fees)[id]
      fees.each { |fee| assert_nil model.replay(fees-[fee])[id] }
      [proof&.types,fees.size]
    end
  end

  def test_lifetime
    assert_equal [Set["nil","::Integer"],2],trial("@price = base","@base = 1",extra:"def base; @base; end")
    assert_nil trial("@price = base","@base = 1",extra:"def base; @base; missing; end").first
    assert_equal [Set["nil","::Integer"],2],trial("@price = @base","@base = 1")
    assert_equal [Set["nil","::Integer"],2],trial("n = @base; @price ||= n","@base = 1; @base = @price")
    assert_equal [Set["nil"],1],trial("@price = @price","nil")
    assert_nil trial("@price = @base","@base = missing").first
    assert_nil trial("@price = @base","@base = 1",extra:"attr_writer :base").first
    assert_nil trial("@price = @base","@base = 1; @base = missing").first
  end
end
