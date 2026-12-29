# frozen_string_literal: true

require "minitest/autorun"
require_relative "generator_lookup"

class GeneratorLookupTest < Minitest::Test
  def test_shadow_and_gap
    generated = "Shop::GeneratedAttributeMethods"
    dest = ["::#{generated}",false,"price"]
    body = ["shop.rb",1,"price"]
    modules = {"Shop"=>{"objects"=>["Shop",generated],"methods"=>{}},
      generated=>{"methods"=>{"price"=>body}}}
    assert_equal :base_only,Chain::GeneratorLookup.lookup(modules,dest)
    modules["Market"] = {"objects"=>["Market","Shop",generated]}
    assert_equal :unknown,Chain::GeneratorLookup.lookup(modules,dest)
    modules["Market"]["methods"] = {}
    assert_equal :with_descendants,Chain::GeneratorLookup.lookup(modules,dest)
    modules["Market"]["methods"]["price"] = body
    assert_equal :shadow,Chain::GeneratorLookup.lookup(modules,dest)
  end
end
