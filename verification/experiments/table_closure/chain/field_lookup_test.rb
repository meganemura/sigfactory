# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "field_lookup"

class FieldLookupTest < Minitest::Test
  def test_incomplete_chain
    modules = { "Shop" => { "objects" => %w[Missing Base] },
                "Base" => { "methods" => { "buy" => ["shop.rb", 2, "buy"] } } }
    assert_equal [:gap], Chain::FieldLookup.first(modules, ["::Shop", false, "buy"])
  end

  def test_read_only_matching
    Dir.mktmpdir do |root|
      file = File.join(root, "shop.rb")
      File.write(file, "class Shop\n  def self.buy(item:); item; end\nend\n")
      modules = { "Shop" => { "itself" => ["<Shop>"], "own" => {
        "buy" => ["/runbox/product/shop.rb", 2, "buy"]
      } } }
      scan = Chain::FieldLookup.new
      scan.scan(Prism.parse("class Order; def save; Shop.buy(item: @item); end; end").value)
      scan.index_files(root, "product")
      assert_equal 1, scan.measure_lookup(modules).fetch(:beyond).fetch(:slots)
      refute scan.local_body(["::Shop", true, "buy"], ["/runbox/product/shop.rb", 1, "buy"])
      refute scan.local_body(["::Shop", true, "buy"], ["/runbox/product/../shop.rb", 2, "buy"])
    end
  end
end
