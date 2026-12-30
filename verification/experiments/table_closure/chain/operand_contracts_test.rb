# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "operand_contracts"

class OperandContractsTest < Minitest::Test
  def trial(seed,input:"::Integer",reason: :complex_call,parameters:"()",field:false,call:"item",body:"unknown",pin:true,late:Set.new)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def run(x); #{call}; end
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
      def pins.gem_contract(*) = :missing
      pins.define_singleton_method(:pinned_source) { |_| pin ? [root,"#{root}/app/shop.rb"] : :unknown }
      mods["Shop"]["methods"]["item"] = ["/runbox/gems/shop.rb",3,"item"]
      table = {"modules"=>mods,"constants"=>mods.keys}
      dir = File.join(root,"sig/sigfactory")
      FileUtils.mkdir_p(dir)
      File.write("#{dir}/shop.rbs","class ::Shop\n def item: #{parameters} -> (#{seed})\nend\n")
      registry = Chain::OperandContracts.new(table,late).load_product(root,pins)
      klass = field ? Chain::OperandContracts::Fields : Chain::OperandContracts::Returns
      scan = klass.new(table,late).index(root,pins)
      scan.registry = registry
      id = field ? "v:::Shop@price" : "m:::Shop#run"
      graph = Chain::Graph.new
      graph.add(id,:outside,stop: reason)
      arg = "p:::Shop#run(x)"
      graph.add(arg,:outside,stop: :outside)
      model = Chain::ProductBaseline.new([graph,[id,arg],[],[],[]],{id=>[:untyped,nil],arg=>[:typed,input]})
      out = scan.apply(model)
      out.replay(out.prices.keys.grep(/^review:/))[id]
    end
  end

  def test_operand
    assert_equal Set["::Ticket"],trial("::Ticket",call:"item(x)",parameters:"(::Integer)",reason: :call_result).types
    proof = trial("::Ticket",call:"y=x; item(y)",parameters:"(::Integer)")
    assert_equal Set["::Ticket"],proof.types
    assert_includes proof.products,"p:::Shop#run(x)"
    assert_equal 2,proof.products.size
    assert_includes proof.assumptions,:operand_contract
    assert_nil trial("::Ticket",call:"item(x)",parameters:"(::Integer)",input:"::Integer | ::String")
    assert_nil trial("::Ticket",call:"item(x)",parameters:"(::Integer)",input:"untyped")
    assert_nil trial("::Ticket",call:"item(x)",parameters:"(::Integer)",pin:false)
  end

  def test_all_overloads
    args = "(::Integer) -> ::Ticket\n | (::String)"
    p = trial("::Pass",call:"item(x)",parameters:args,input:"::Integer | ::String")
    assert_equal Set["::Pass","::Ticket"],p.types
    assert_equal 3,p.products.size
    assert_nil trial("::Pass",call:"item(x)",parameters:args,input:"::Integer?")
  end

  def test_field
    p = trial("::Ticket",call:"@price=item(limit: x); nil",field:true,parameters:"(limit: ::Integer)")
    assert_equal Set["::Ticket","nil"],p.types
    assert_equal 1,p.decisions.size
    assert_nil trial("::Ticket",call:"item(limit: x)",parameters:"(limit: ::String)")
  end
end
