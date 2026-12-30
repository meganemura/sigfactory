# frozen_string_literal: true

require "minitest/autorun"
require_relative "marker_writer"
require_relative "marker_rank"
require_relative "marker_audit"

class MarkerTest < Minitest::Test
  RBS_TEXT = "class ::Shop\n  def buy: (untyped item, size: untyped) -> untyped\nend\n"
  ITEM = "p:::Shop#buy(item)"
  PRICE = "l:::Shop#price"

  def test_temporary_rbs
    files = {"shop.rbs"=>RBS_TEXT.freeze}
    writer = Chain::MarkerWriter.new("shop.rbs"=>{ITEM=>"::KeystoneTrace1",
      "l:::Shop#buy"=>"::KeystoneTrace2"})
    changed = writer.overlay(files)
    assert_includes changed["shop.rbs"],"(::KeystoneTrace1 item, size: untyped) -> ::KeystoneTrace2"
    assert_equal files["shop.rbs"],RBS_TEXT
    assert_equal changed,writer.overlay(files)
    assert_equal [["::KeystoneTrace1","::KeystoneTrace2"]]*2,writer.rounds
    typed = {"shop.rbs"=>RBS_TEXT.gsub("untyped","::String")}
    assert_equal typed,writer.overlay(typed)
    assert_empty writer.rounds.last
    assert_raises(ArgumentError,RuntimeError) { Chain::MarkerWriter.new("x"=>{ITEM=>"::String"}) }
  end

  def test_receiver_chain_and_parameter
    rank = Chain::MarkerRank.new
    rank.eligible.merge([ITEM,PRICE])
    rank.instance_variable_set(:@targets,Set["m:::Shop#buy"])
    source = "def buy(item); x = price; x.round; item.to_s; end"
    pos = ->(column) { {"line"=>1,"column"=>column} }
    calls = ["price","x.round","item.to_s"].map do |expr|
      i = source.index(expr)
      {"start"=>pos.call(i),"end"=>pos.call(i+expr.size),"method_name"=>expr.split(".").last,
       "kind"=>"typed","return_type"=>"untyped","method_decls"=>expr=="price" ? ["::Shop#price"] : []}
    end
    data = {"results"=>[{"class_name"=>"::Shop","start"=>pos.call(0)}],"calls"=>calls}
    rank.file("shop.rb",Prism.parse(source).value,data)
    assert_equal 2,rank.counts[PRICE].size
    assert_equal 2,rank.counts[ITEM].size
    assert_equal Set["m:::Shop#buy"],rank.covered[ITEM]
  end

  def test_exclusion_and_factorial_contrasts
    control = (1..8).to_h { |id| [id,[:untyped,nil]] }
    make = ->(*ids) { control.merge(ids.to_h { |id| [id,[:typed,"::KeystoneTrace1"]] }) }
    arms = {both: make.call(1,2,3,4,5).merge(6=>[:interface,nil],7=>[:typed,"::Array[untyped]"]),
      l: make.call(2,4,8),p: make.call(1,3,4)}
    labels = Chain::MarkerAudit.labels(control,control.keys.to_set,Set[1],arms)
    assert_equal %i[entry library parameter either joint interface excluded untyped],labels.values.map(&:first)
    arms[:both].delete(5)
    assert_raises(RuntimeError) { Chain::MarkerAudit.labels(control,control.keys.to_set,Set[1],arms) }
  end
end

require_relative "marker_experiment"

class MarkerExperimentTest < Minitest::Test
  def test_one_global_budget_and_no_double_counting
    scores = {"A"=>{"p:a"=>[5,"a.rbs",2],"l:b"=>[4,"b.rbs",1]},"B"=>{"l:c"=>[6,"c.rbs",1]}}
    top,plans = Chain::MarkerExperiment.plans(scores,limit: 2)
    assert_equal ["l:c","p:a"],top.map { |(app,id),_| id }
    assert_empty plans["A"][:l]
    assert_equal plans["B"][:both],plans["B"][:l]
    assert_equal "::KeystoneTrace2",plans["A"][:p].fetch("a.rbs").fetch("p:a")
  end

  def test_ambiguous_calls_are_not_traced
    call = {"start"=>1,"end"=>2,"method_name"=>"take","return_type"=>"untyped"}
    before = {"shop.rb"=>{"calls"=>[call]}}
    marked = call.merge("return_type"=>"::KeystoneTrace1")
    after = {"shop.rb"=>{"calls"=>[marked]}}
    assert_equal 1,Chain::MarkerExperiment.reach(before,after).fetch(:marked)
    after["shop.rb"]["calls"] << marked
    assert_equal 0,Chain::MarkerExperiment.reach(before,after).fetch(:comparable)
  end
end
