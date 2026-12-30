# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "product_method_types"

class ProductMethodTypesTest < Minitest::Test
  OUT = "m:::Shop#buy"
  INPUT = "p:::Shop#buy(item)"

  def self.pins
    @pins ||= Dir.mktmpdir do |dir|
      File.write(File.join(dir,"shop.rbs"),<<~RBS)
        class Shop
          def pick: [X] (X, X) -> X?
          def many: [X] (X, *X, label: X, **X) -> X
          def alternatives: [X] (X) -> X
                          | (::String) -> ::Symbol
          def bad: [X] (X) -> X
                 | (untyped) -> bool
          def nested: [X] (X, Array[X]) -> X
          def wrap: [X] (X) -> Array[X]
          def bounded: [X < String] (X) -> X
          def forward: [X] (X) -> X
        end
      RBS
      Chain::FixedContracts.new(Pathname(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT),signature_dir: dir)
    end
  end

  def proof(code,input: "::String",late: Set.new)
    tree = Prism.parse("class Shop; def buy(item); #{code}; end; end").value
    methods = %w[pick many alternatives bad nested wrap bounded forward].to_h { |n| [n,0] }
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods},
      "String"=>{"class"=>true},"Symbol"=>{"class"=>true},"Integer"=>{"class"=>true},"Array"=>{"class"=>true,"objects"=>["Array"]}}
    scan = Chain::ProductMethodTypes.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree,[[1,"/app/shop.rb",0]],self.class.pins)
    call = ResponseRoute.nodes(tree).grep(Prism::CallNode).first
    g = Chain::Graph.new
    g.add(OUT,:return,stop: :complex_call)
    g.add(INPUT,:pass,stop: :outside)
    inv = {OUT=>[:untyped,nil],INPUT=>input ? [:typed,input] : [:untyped,nil]}
    m = Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv)
    site = [["::Shop",false,"buy"],call.type,call.location.start_offset,call.location.end_offset]
    app = scan.apply_arguments(m,g,{}, {OUT=>[[g.rows.fetch(OUT).first,site]]},Set[OUT])
    fees = app.prices.select { |_,v| v == :review }.keys
    fees.each { |fee| assert_empty app.replay(fees - [fee]) }
    app.replay(fees)[OUT]
  end

  def test_all_suppliers
    result = proof("pick(item,1)")
    assert_equal Set["::String","::Integer","nil"],result.types
    assert_equal Set[INPUT],result.products
    %i[method_substitution rbs fixed_definitions].each { |a| assert_includes result.assumptions,a }
    assert_equal Set["::String","::Integer","::Symbol","nil"],proof("many(item,1,label: :tag,other: nil)").types
    assert_equal Set["::String","::Symbol"],proof("alternatives(item)").types
    assert_equal Set["::String","::Integer"],proof("nested(1,item)",input: "::Array[::String]").types
    assert_equal Set["::Array[::String]"],proof("wrap(item)").types
    assert_equal 2,proof("forward(forward(item))").decisions.size
  end

  def test_unknowns
    assert_nil proof("pick(1,item)",input: nil)
    assert_nil proof("many(1,label: item)",input: nil)
    assert_nil proof("bad(item)")
    assert_nil proof("nested(item,[1])")
    assert_nil proof("bounded(item)")
    assert_nil proof("forward(item)",late: Set[["Shop","forward"]])
  end
end
