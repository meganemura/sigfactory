# frozen_string_literal: true

require "minitest/autorun"
require_relative "schema_owners"

class SchemaOwnersTest < Minitest::Test
  def test_model_accessor_shadowing
    generated = "Shop::GeneratedAttributeMethods"
    modules = {"Shop"=>{"objects"=>["Shop",generated,"ActiveRecord::Base"],"methods"=>{}},
               generated=>{"methods"=>{"price"=>["generator.rb",2,"price"]}}}
    id = "p:::Shop#sell(price)"
    assert_equal :generated,Chain::SchemaOwners.state(modules,id,"price")
    modules["Shop"]["methods"]["price"] = ["shop.rb",1,"price"]
    assert_equal :other_method,Chain::SchemaOwners.state(modules,id,"price")
  end
end
