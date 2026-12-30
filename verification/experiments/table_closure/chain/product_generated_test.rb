# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "product_generated"

class ProductGeneratedTest < Minitest::Test
  OUT = "m:::Shop.buy"
  class Pins < Chain::FixedContracts
    def initialize; end
    def pinned_source(path) = path == "/runbox/gems/shop.rb" ? ["shop","shop.rb"] : :unknown
    def gem_contract(*) = :no_signature_files
  end

  def experiment(expr = "price",signature: "() -> ::Integer",late: Set.new,path: "/runbox/gems/shop.rb",duplicate: false)
    tree = Prism.parse("class Shop; def self.buy; #{expr}; end; end").value
    call = ResponseRoute.nodes(tree).grep(Prism::CallNode).find { |node| node.name == :price }
    methods = {"price"=>[path,1,"price"],"store"=>[path,2,"store"]}
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"itself"=>["<Shop>"],"own"=>methods,
      "methods"=>{"price"=>[path,1,"price"]}}}
    scan = Chain::ProductGenerated.new({"constants"=>mods.keys,"modules"=>mods},late)
    scan.setup(tree,[[2,"/shop.rb",0]],Pins.new)
    Dir.mktmpdir do |dir|
      root = File.join(dir,"sig/sigfactory")
      FileUtils.mkdir_p(root)
      src = "class ::Shop\n def self.price: #{signature}\n def price: #{signature}\n def self.store: () -> ::Shop\nend\n"
      File.write(File.join(root,"shop.rbs"),duplicate ? src*2 : src)
      scan.read_generated(dir)
    end
    graph = Chain::Graph.new
    graph.add(OUT,:return,stop: :complex_call)
    model = Chain::ProductBaseline.new([graph,[OUT],[],[],[]],{OUT=>[:untyped,nil]})
    site = [["::Shop",true,"buy"],call.type,call.location.start_offset,call.location.end_offset]
    scan.apply_external(model,graph,{},OUT=>[[graph.rows.fetch(OUT).first,site]])
  end

  def test_chain
    ["price","Shop.store.price"].each_with_index do |expr,i|
      m = experiment(expr)
      assert_empty m.replay([])
      fees = m.prices.select { |_,v| v == :review }.keys
      assert_equal i+1,fees.size
      fees.each { |fee| assert_empty m.replay(fees - [fee]) }
      proof = m.replay(fees).fetch(OUT)
      assert_equal Set["::Integer"],proof.types
      assert_equal i+1,proof.products.size
      assert_includes proof.assumptions,:rbs
      assert_includes proof.assumptions,:fixed_definitions
    end
  end

  def test_rejections
    [experiment("price(1)"),experiment("price { 1 }"),experiment(duplicate: true),
     experiment(path: "/runbox/gems/new.rb"),experiment(late: Set[["Shop","price"]]),
     *%w[untyped top void ::Object _Reader].map { |t| experiment(signature: "() -> #{t}") }].each do |m|
      assert_empty m.requirements.fetch(OUT)
    end
  end
end
