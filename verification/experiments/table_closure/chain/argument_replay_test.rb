# frozen_string_literal: true

require "minitest/autorun"
require_relative "argument_replay"
require_relative "argument_trace"

class ArgumentReplayTest < Minitest::Test
  ID = "p:::Shop#sell(item)"
  INPUT = "p:::Shop#buy(value)"
  REASON = "the value passed at app/shop.rb:4 is untyped, so sigfactory leaves it untyped"

  def shop(second: "sell(nil)",loose: true,late: Set.new,proxy: false,klass: true)
    source = <<~SRC
      class Shop
        def sell(item); item; end
        def buy(value)
          sell(value)
          #{second}
        end
      end
    SRC
    modules = {"Shop"=>{"class"=>klass,"methods"=>{"sell"=>["/runbox/app/app/shop.rb",2,"sell"]},"objects"=>["Shop"]}}
    scan = Chain::ArgumentReplay.new({"modules"=>modules,"constants"=>["Shop"]},late)
    scan.index("app/shop.rb",Prism.parse(source).value,{})
    graph = Chain::Graph.new
    graph.add(ID,:entry,stop: :no_visible_call)
    graph.add(INPUT,:outside,stop: :unknown)
    original = Chain::ProductBaseline.new([graph,[ID,INPUT],[],[],[]],{ID=>[:untyped,nil],INPUT=>[:typed,"::Item"]})
    site = ["app/shop.rb",4,"sell","typed","self",["::Shop#sell"],[],{},nil,{"item"=>"untyped"}]
    site[4,2] = ["singleton(::Shop)",["::Shop.sell"]] if proxy
    other = site.dup
    other[1] = 5
    trace = {ID=>[[REASON,[["req","item"]],nil,[site],loose ? [other] : []]]}
    app = scan.apply(original,{ID=>REASON},trace)
    assert_empty original.replay([])
    [app,scan.outcomes.fetch(ID)]
  end

  def test_join_keeps_possible_nil_and_prices_coverage
    app,status = shop
    assert_equal :linked,status
    assert_empty app.replay([])
    fees = app.prices.select { |_,v| v==:review }.keys
    assert_equal 1,fees.size
    proof = app.replay(fees).fetch(ID)
    assert_equal Set["::Item","nil"],proof.types
    assert_equal Set[INPUT],proof.products
    assert_includes proof.assumptions,:fixed_definitions
  end

  def test_refuse_ambiguous_or_unknown_possible_call
    assert_equal :position,shop(second: "sell(1); sell(2)").last
    assert_equal :producer,shop(second: "sell(external)").last
    assert_equal :binding,shop(second: "sell(*value)").last
    assert_equal :block,shop(second: "tap { |value| sell(value) }").last
    assert_equal :linked,shop(second: "tap { sell(value) }").last
    assert_equal :block,shop(second: "tap { sell(value) }; value = 2").last
  end

  def test_late_override_needs_review
    app,status = shop(late: Set[["Shop","sell"]])
    assert_equal :linked,status
    assert_equal 3,app.prices.values.count(:review)
  end

  def test_generated_class_call_does_not_prove_instance_dispatch
    assert_equal :proxy,shop(proxy: true).last
    app,status = shop(klass: false)
    assert_equal :linked,status
    assert_equal 3,app.prices.values.count(:review)
  end

  def test_trace_preserves_answers
    answer = [["item",[nil,REASON]]]
    backend = Module.new
    backend.define_singleton_method(:types) { |*args,**options| answer }
    trace = Chain::ArgumentTrace.new
    backend.singleton_class.prepend(trace.hook)
    method = Struct.new(:owner,:name,:parameters).new("::Shop","sell",[])
    assert_same answer,backend.types(method,[],loose: [])
    assert_equal REASON,trace.rows.fetch(ID).last.first
  end
end
