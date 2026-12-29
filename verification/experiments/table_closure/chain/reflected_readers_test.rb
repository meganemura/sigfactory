# frozen_string_literal: true

require "minitest/autorun"
require_relative "reflected_readers"

class ReflectedReadersTest < Minitest::Test
  def setup
    @owner = "Shop::GeneratedAssociationMethods"
    @path = "/lib/active_record/associations/builder/association.rb"
    @token = "external:" + JSON.generate([["::#{@owner}",false,"item"],nil])
    @entry = {"name"=>"item","model"=>"Item","polymorphic"=>false,"collection"=>false,"macro"=>"belongs_to"}
    models = [{"name"=>"Shop","associations"=>[@entry]},{"name"=>"Item"}]
    @methods = {}
    mods = {"Shop"=>{"objects"=>["Shop",@owner],"methods"=>@methods},"Item"=>{},
      @owner=>{"methods"=>{"item"=>[@path,1,"item"]}}}
    @late = Set.new
    pins = Object.new
    def pins.pinned_source(path)
      [nil,__FILE__]
    end
    line = File.readlines(__FILE__).index { |s| s.strip == 'def #{name}' }
    mods[@owner]["methods"]["item"][1] = line + 1
    @scan = Chain::ReflectedReaders.new({"modules"=>mods,"constants"=>[]},@late,models,pins)
  end

  def test_reader
    assert_equal ["::Item","nil"],@scan.result(@token)
    @entry["polymorphic"] = true
    assert_nil @scan.result(@token)
  end

  def test_collection
    @entry.merge!("collection"=>true,"macro"=>"has_many")
    assert_equal ["::ActiveRecord::Associations::CollectionProxy"],@scan.result(@token)
    @methods["item"] = 0
    assert_nil @scan.result(@token)
  end

  def test_late
    @late << ["Shop","item"]
    assert_empty @scan.edges([@token])
  end
end
__END__
def #{name}
