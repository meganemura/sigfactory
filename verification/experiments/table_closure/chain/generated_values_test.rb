# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "generated_values"

class GeneratedValuesTest < Minitest::Test
  def trial(seed,parameters:"()",field:false,call:"item",body:"unknown",pin:true,late:Set.new)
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
      File.write("#{dir}/shop.rbs","class ::Shop\n def item: #{parameters} -> (#{seed})\nend\n")
      registry = Chain::GeneratedValues.new(table,late).load_product(root,pins)
      klass = field ? Chain::GeneratedValues::Fields : Chain::GeneratedValues::Returns
      scan = klass.new(table,late).index(root,pins)
      scan.registry = registry
      id = field ? "v:::Shop@price" : "m:::Shop#run"
      graph = Chain::Graph.new
      graph.add(id,:outside,stop: :call_result)
      model = Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]})
      out = scan.apply(model)
      out.replay(out.prices.keys.grep(/^review:/))[id]
    end
  end

  def test_nested
    type = "::Hash[::Symbol, ::Array[::Ticket?]]"
    proof = trial(type)
    assert_equal Set[type],proof.types
    assert_equal 1,proof.products.size
    assert_includes proof.assumptions,:generated_value
    assert_includes proof.assumptions,:rbs
    assert_includes proof.assumptions,:fixed_definitions
    field = trial(type,field:true,call:"@price=item; nil")
    assert_equal Set["nil",type],field.types
    assert_equal 1,field.decisions.size
  end

  def test_union_and_argument_shape
    type = "::Array[::Ticket] | ::Array[::Pass]"
    assert_equal Set[type],trial(type).types
    assert_nil trial("::Array[::Ticket]",call:"item(1)")
    assert_nil trial("::Array[::Ticket]",call:"item { 1 }")
    assert_nil trial("::Hash[::Ticket]")
  end

  def test_keywords
    p = trial("::Array[::Ticket]",parameters:"(limit: ::Integer)",call:"item(limit: 1)")
    assert_equal Set["::Array[::Ticket]"],p.types
    assert_nil trial("::String",parameters:"(limit: ::Integer)",call:"item(limit: false)")
  end

  def test_incomplete
    assert_nil trial("::Array")
    assert_nil trial("::Array[untyped]")
    assert_nil trial("::Array[::Object]")
    assert_nil trial("::Ticket | top")
    assert_nil trial("::Ticket",late:Set[["Shop","item"]])
    assert_nil trial("::Ticket",pin:false)
    assert_nil trial("::Ticket",call:"item.price")
  end
end
