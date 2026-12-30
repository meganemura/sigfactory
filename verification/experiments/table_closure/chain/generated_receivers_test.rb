# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "generated_receivers"

class GeneratedReceiversTest < Minitest::Test
  def trial(seed,field:false,call:"item.price",body:"unknown",pin:true,late:Set.new)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def run; #{call}; end
          def item; #{body}; end
        end
        class Ticket
          def price; 1; end
        end
        class Pass
          def price; 'free'; end
        end
      SRC
      mods = {"Shop"=>{"run"=>2,"item"=>3},"Ticket"=>{"price"=>6},"Pass"=>{"price"=>9},"Array"=>{"size"=>0}}
      mods.each do |host,lines|
        methods = lines.to_h { |k,n| [k,n.zero? ? 0 : ["/runbox/app/app/shop.rb",n,k]] }
        mods[host] = {"class"=>true,"objects"=>[host],"methods"=>methods}
      end
      pins = Chain::FixedContracts.allocate
      def pins.resolve(*args,**opts)
        [Set["::Integer"],["size"]] if args==["Array",false,"size",0]
      end
      pins.define_singleton_method(:pinned_source) { |_| pin ? [root,"#{root}/app/shop.rb"] : :unknown }
      mods["Shop"]["methods"]["item"] = ["/runbox/gems/shop.rb",3,"item"]
      table = {"modules"=>mods,"constants"=>mods.keys}
      dir = File.join(root,"sig/sigfactory")
      FileUtils.mkdir_p(dir)
      File.write("#{dir}/shop.rbs","class ::Shop\n def item: () -> (#{seed})\nend\n")
      registry = Chain::GeneratedReceivers.new(table,late).load_product(root,pins)
      klass = field ? Chain::GeneratedReceivers::Fields : Chain::GeneratedReceivers::Returns
      scan = klass.new(table,late).index(root,pins)
      scan.registry = registry
      id = field ? "v:::Shop@price" : "m:::Shop#run"
      graph = Chain::Graph.new
      graph.add(id,:outside,stop: :receiver)
      model = Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]})
      out = scan.apply(model)
      out.replay(out.prices.keys.grep(/^review:/))[id]
    end
  end

  def test_union
    proof = trial("::Ticket | ::Pass")
    assert_equal Set["::Integer","::String"],proof.types
    assert_equal 1,proof.products.size
    assert_includes proof.assumptions,:generated_rbs
    assert_includes proof.assumptions,:fixed_definitions
    assert_nil trial("::Ticket | ::Pass",late:Set[["Pass","price"]])
    assert_nil trial("::Ticket | untyped")
    assert_nil trial("::Ticket",pin:false)
    assert_nil trial("::Ticket",late:Set[["Shop","item"]])
    assert_nil trial("::Object")
  end

  def test_erasure
    proof = trial("::Array[::Pass]",call:"item.size")
    assert_equal Set["::Integer"],proof.types
    assert_includes proof.products.first,"::Array[::Pass]"
    assert_nil trial("::Array[untyped]",call:"item.size")
  end

  def test_field
    p = trial("::Ticket",call:"@price=item.price; nil",field:true)
    assert_equal Set["nil","::Integer"],p.types
    assert_equal 1,p.decisions.size
    assert_equal 1,p.products.size
    assert_nil trial("::Ticket",call:"@price=item.price; nil",field:true,pin:false)
  end

  def test_argument
    Dir.mktmpdir do |dir|
      tree = Prism.parse("class Shop\n def run; item.save(1); end\nend\nclass Ticket\n def save(x); end\nend").value
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{"item"=>["/runbox/gems/item.rb",1,"item"]}},
        "Ticket"=>{"class"=>true,"objects"=>["Ticket"],"methods"=>{"save"=>["/runbox/app/shop.rb",5,"save"]}}}
      table = {"modules"=>mods,"constants"=>mods.keys}
      pins = Chain::FixedContracts.allocate
      def pins.pinned_source(path) = [path,path]
      FileUtils.mkdir_p("#{dir}/sig/sigfactory")
      File.write("#{dir}/sig/sigfactory/shop.rbs","class ::Shop\n def item: () -> ::Ticket\nend")
      scan = Chain::GeneratedReceivers::Inputs.new(table,Set.new).setup(tree,[[6,"/shop.rb",0]],pins)
      scan.registry = Chain::GeneratedReceivers.new(table,Set.new).load_product(dir,pins)
      id = "p:::Ticket#save(x)"
      graph = Chain::Graph.new
      graph.add(id,:outside,stop: :receiver)
      model = Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]})
      out = scan.apply(model)
      fees = out.prices.keys.grep(/^dispatch:/)
      assert_equal 2,fees.size
      fees.each { |fee| assert_nil out.replay(fees-[fee])[id] }
      proof = out.replay(fees).fetch(id)
      assert_equal Set["::Integer"],proof.types
      assert_equal 1,proof.products.size
    end
  end
end
