# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_hosts"

class ProductHostsTest < Minitest::Test
  OUT = "m:::Sale#quote"
  PINS = Chain::FixedContracts.new(Pathname(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT))

  def trial(expr: "price.length",branch: "'sale'",late: Set.new,missing: false,pins: PINS,gem: false)
    tree = Prism.parse(<<~SRC)
      module Sale
        def quote; #{expr}; end
        def price; self.label; end
      end
      class Shop
        def label; 'shop'; end
      end
      class Branch
        def label; #{branch}; end
      end
    SRC
    assert tree.success?
    entry = ->(line,name) { ["/runbox/app/shop.rb",line,name] }
    mods = {"Sale"=>{"methods"=>{"quote"=>entry.call(2,"quote"),"price"=>entry.call(3,"price")}},
      "Shop"=>{"class"=>true,"objects"=>["Shop","Sale"],"methods"=>{"label"=>entry.call(6,"label")}},
      "Branch"=>{"class"=>true,"objects"=>["Branch","Shop","Sale"],
        "methods"=>{"label"=>entry.call(9,"label")}},
      "String"=>{"class"=>true,"objects"=>["String"],"methods"=>{"length"=>0}}}
    mods["Branch"]["methods"]["label"] = ["/runbox/app/else.rb",9,"label"] if missing
    mods["Sale"]["methods"]["price"] = ["/runbox/gems/shop.rb",1,"price"] if gem
    scan = Chain::ProductHosts.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[11,"/shop.rb",0]],pins)
    call = ResponseRoute.nodes(tree.value).grep(Prism::CallNode).find { |n| n.location.start_line == 2 }
    graph = Chain::Graph.new
    graph.add(OUT,:return,stop: :complex_call)
    inv = [OUT,"m:::Sale#price","m:::Shop#label","m:::Branch#label"].to_h { |id| [id,[:untyped,nil]] }
    model = Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv)
    site = [["::Sale",false,"quote"],call.type,call.location.start_offset,call.location.end_offset]
    scan.apply_hosts(model,graph,{}, {OUT=>[[graph.rows.fetch(OUT).first,site]]},Set[OUT])
  end

  def test_all_hosts_and_nested_charges
    m = trial
    fees = m.prices.select { |_,kind| kind == :review }.keys
    assert_equal 3,fees.size
    fees.each { |fee| assert_empty m.replay(fees - [fee]) }
    proof = m.replay(fees).fetch(OUT)
    assert_equal Set["::Integer"],proof.types
    assert_includes proof.assumptions,:host_coverage
    assert_includes proof.assumptions,:rbs
  end

  def test_unknown_override_recursion_and_rebinding
    [trial(branch: "unknown"),trial(branch: "self.price"),trial(missing: true),
     trial(late: Set[["Branch","label"]]),trial(expr: "price { break 1 }")].each do |m|
      assert_empty m.requirements.fetch(OUT)
    end
  end

  class Pins
    def pinned_source(path) = path == "/runbox/gems/shop.rb" ? ["shop","shop.rb"] : :unknown
    def gem_contract(*) = :no_match
  end

  def test_pinned_leaf_is_never_a_free_type_or_receiver
    m = trial(expr: "price",pins: Pins.new,gem: true)
    fee = m.prices.key(:review)
    contract = m.prices.key(:external)
    assert_empty m.replay([fee])
    assert_empty m.replay([contract])
    proof = m.replay([fee,contract]).fetch(OUT)
    assert_equal Set[[:decision,contract]],proof.types
    assert_includes proof.assumptions,:external_coverage
    assert_empty trial(pins: Pins.new,gem: true).requirements.fetch(OUT)
  end
end
