# frozen_string_literal: true

require "minitest/autorun"
require "tempfile"
require_relative "receiver_builders"

class ReceiverBuildersTest < Minitest::Test
  def setup
    @shop = {"class"=>true,"objects"=>["Shop","Kernel"],"methods"=>{},
      "itself"=>["<Shop>","Class"],"own"=>{}}
    modules = {"Shop"=>@shop,"Kernel"=>{"methods"=>{"class"=>0}},"Class"=>{"methods"=>{"new"=>0}}}
    @late = Set.new
    @scan = Chain::BuilderArguments.new({"modules"=>modules,"constants"=>[]},@late)
  end

  def result(body)
    Tempfile.create(["shop",".rb"]) do |f|
      f.write("def copy; #{body}; end")
      f.flush
      call = Prism.parse("copy").value.statements.body.first
      @scan.gem_literal(f.path,1,"copy",call: call,receiver: "::Shop") { [nil] }
    end
  end

  def test_identity_and_fresh_instance
    assert_equal Set["::Shop"],result("return self if ready; self.class.new(input)")
    assert_equal :other_exit,result("return input if ready; self.class.new")
    assert_equal :other_exit,result("input.class.new")
    assert_equal :other_exit,result("self.class.new { input }")
  end

  def test_dispatch
    @shop["own"]["new"] = ["shop.rb",1,"new"]
    assert_equal :other_exit,result("self.class.new")
    @shop["own"].clear
    @late << ["Shop","class"]
    assert_equal :other_exit,result("self.class.new")
  end
end
