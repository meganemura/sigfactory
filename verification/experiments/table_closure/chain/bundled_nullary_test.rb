# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "bundled_nullary"

class BundledNullaryTest < Minitest::Test
  def setup
    premise = Sigfactory::Contracts::Premise.new(gem: "shop",path: "shop.rb",key: "Shop#price@0",bodies: ["good"])
    member = Data.define(:owner,:name,:answered_by,:shape,:type,:partial,:generator,:defined_by,:gem,:path)
    @member = member.new("Shop","price",nil,"()","() -> ::Integer",false,nil,nil,"shop","shop.rb")
    @rule = Data.define(:premises,:typed,:withdrawn,:assumed).new([premise],[@member],nil,["fixed"])
    @body = Chain::BundledBodies::Body.new("shop","1","shop.rb","Shop#price@0","good","active",nil)
    @token = 'external:[["::Shop",false,"price"],null]'
    @late = Set.new
    mods = {"Shop"=>{"objects"=>["Shop"],"methods"=>{"price"=>["/gem/shop.rb",1,"price"]}}}
    @scan = Chain::NominalSeeds.new({"modules"=>mods,"constants"=>[]},@late)
  end

  def check(text = "def price = 1",withdrawn = [])
    Dir.mktmpdir do |dir|
      root = File.join(dir,"shop")
      Dir.mkdir(root)
      path = File.join(root,"shop.rb")
      File.write(path,text)
      pins = Object.new
      pins.define_singleton_method(:pinned_source) { |_| [root,path] }
      Chain::BundledNullary.new([@rule],[@body]).check(@token,@scan,pins,withdrawn)
    end
  end

  def test_shape
    assert_equal ["::Integer",["fixed"]],check
    assert_equal :parameters,check("def price(x) = x")
    @rule.typed[0] = @member.with(type: "() -> untyped")
    assert_equal :result,check
  end

  def test_premises
    assert_equal :withdrawn,check("def price = 1",["fixed"])
    @late << ["Shop","price"]
    assert_equal :dispatch,check
  end
end
