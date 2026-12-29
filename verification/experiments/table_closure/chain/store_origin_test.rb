# frozen_string_literal: true

require "minitest/autorun"
require_relative "store_origin"

class StoreOriginTest < Minitest::Test
  def setup
    core = "ActiveRecord::Core::ClassMethods"
    @modules = {
      "Shop" => { "class" => true, "objects" => ["Shop", "ActiveRecord::Base"],
                  "itself" => ["<Shop>", core, "ActiveRecord::Querying"], "own" => {} },
      "Shop::ActiveRecord_Relation" => { "objects" => ["ActiveRecord::Relation", "ActiveRecord::FinderMethods"] },
      "ActiveRecord::Relation" => { "methods" => {} }
    }
    [core, "ActiveRecord::Querying", "ActiveRecord::FinderMethods"].each do |owner|
      @modules[owner] = { "methods" => { "find_by" => [] } }
    end
  end

  def infer(extra = "")
    scan = Chain::StoreOrigin.new
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def load
          item = Shop.find_by(active: true) if ready
          #{extra}
          @item = item
        end
      end
    RUBY
    scan.build
    scan.origins(@modules, [scan.field(["::Shop"], :@item)]).values
  end

  def test_optional_origin
    assert_equal [[:local_find, "::Shop | nil"]], infer
    assert_empty infer("item = false")
    assert_empty infer("binding")
    assert_empty infer("@item ||= false")
  end

  def test_shadowed_or_missing_lookup
    @modules["Shop"]["own"]["find_by"] = []
    assert_empty infer
    @modules["Shop"]["own"].clear
    @modules.delete("ActiveRecord::Querying")
    assert_empty infer
  end
end
