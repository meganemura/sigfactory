# frozen_string_literal: true

require "minitest/autorun"
require_relative "recovered_messages"

class RecoveredMessagesTest < Minitest::Test
  SRC = "p:::Shop#buy(item)"
  OUT = "m:::Shop#buy"
  PRICE = "m:::Shop#price"

  def fixture(native:false,type: "::Shop",override: false,late: Set.new,second: false)
    code = "class Shop\n def price; other; end\n def buy(item); item.price; end\nend"
    tree = Prism.parse(code).value
    call = ResponseRoute.nodes(tree).grep(Prism::CallNode).find { |n| n.name == :price }
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],
      "methods"=>{"price"=>["/runbox/app/shop.rb",2,"price"]}}}
    mods["Branch"] = {"class"=>true,"objects"=>["Branch","Shop"],"methods"=>{"price"=>0}} if override
    table = {"constants"=>["Shop"],"modules"=>mods}
    pins = Class.new { def resolve(...) = nil }.new if native
    mods["Shop"]["methods"]["price"] = 0 if native
    scan = Chain::RecoveredMessages.new(table,late).setup(tree,[[5,"/shop.rb",0]],pins)
    g = Chain::Graph.new
    g.add(SRC,:pass,stop: :no_visible_call)
    g.add(PRICE,:return,stop: :unknown_value)
    g.add(OUT,:return,source: SRC,requires: [:free_result])
    req = [SRC,"price",:local_variable_read_node,nil,0,["price"]]
    site = [req,["::Shop",false,"buy"],[call.receiver.location.start_offset,call.receiver.location.end_offset],
      [[call.location.start_offset,call.location.end_offset]],Set[:unknown]]
    sites = {OUT=>[site]}
    fees = Chain::PathPrice.keys(OUT,0,req,false)
    fees << "review:extra" if second
    fees.each do |fee|
      g.add(OUT,:gate,source: fee)
      g.add(fee,:review,stop: :outside)
    end
    inv = {SRC=>[:typed,type],OUT=>[:untyped,nil],PRICE=>[:untyped,nil]}
    [scan,[g,inv.keys,Set.new,fees.to_set,[]],inv,sites]
  end

  def attempt(**opts)
    scan,row,inv,sites = fixture(**opts)
    yield sites if block_given?
    scan.recover(Chain::ProductBaseline.new(row,inv),row.first.rows,sites)
  end

  def test_provider_is_paid
    scan,row,inv,sites = fixture(native:true)
    token = "external:"+JSON.generate([["::Shop",false,"price"],nil])
    row[2] << token
    row.first.add(token,:outside,stop: :outside)
    model = scan.recover(Chain::ProductBaseline.new(row,inv),row.first.rows,sites)
    assert_empty model.replay([])
    assert_equal Set[[:decision,token]],model.replay([token]).fetch(OUT).types
  end

  def test_alignment_and_output
    model = attempt
    assert_empty model.replay([])
    proof = model.replay([PRICE]).fetch(OUT)
    assert_equal Set[[:decision,PRICE]],proof.types
    assert_equal Set[SRC],proof.products
    assert_includes proof.assumptions,:recovered_message
    assert_empty attempt(override:true).requirements.fetch(OUT)
    assert_empty attempt(second:true).requirements.fetch(OUT)
    assert_empty attempt(late:Set[["Shop","price"]]).requirements.fetch(OUT)
    bad = attempt { |sites| sites.fetch(OUT).first.first.last[0] = "other" }
    assert_empty bad.requirements.fetch(OUT)
  end
end
