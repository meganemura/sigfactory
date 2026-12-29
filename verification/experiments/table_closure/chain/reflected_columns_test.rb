# frozen_string_literal: true

require "minitest/autorun"
require_relative "reflected_columns"

class ReflectedColumnsTest < Minitest::Test
  def setup
    owner = "Shop::GeneratedAttributeMethods"
    @token = "external:" + JSON.generate([["::#{owner}",false,"price"],nil])
    @column = {"name"=>"price","type"=>"ActiveModel::Type::Integer","reads"=>"::String","null"=>false}
    models = [{"name"=>"Shop","attributes"=>[@column]}]
    @info = ["/lib/active_model/attribute_methods.rb",File.readlines(__FILE__).size,"price"]
    @methods = {}
    mods = {"Shop"=>{"objects"=>["Shop",owner],"methods"=>@methods},
      owner=>{"methods"=>{"price"=>@info}}}
    @late = Set.new
    pins = Object.new
    def pins.pinned_source(path)
      [nil,__FILE__]
    end
    @scan = Chain::ReflectedColumns.new({"modules"=>mods,"constants"=>[]},@late,models,pins)
  end

  def test_nullable_without_product_labels
    assert_equal ["::Integer","nil"],@scan.result(@token)
    @column["type"] = "Shop::Money"
    assert_nil @scan.result(@token)
  end

  def test_definition
    @info[1] = 1
    assert_nil @scan.result(@token)
    @info[1] = File.readlines(__FILE__).size
    @methods["price"] = 0
    assert_nil @scan.result(@token)
  end

  def test_late
    @late << ["Shop","price"]
    assert_empty @scan.edges([@token])
  end
end
__END__
ActiveSupport::CodeGenerator.batch(generated_attribute_methods, __FILE__, __LINE__) do |owner|
