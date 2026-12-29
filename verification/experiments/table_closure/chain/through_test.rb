# frozen_string_literal: true

require "minitest/autorun"
require_relative "through"

class ThroughTest < Minitest::Test
  def resolve(extra = "", endpoint = "belongs_to :item", shadow: false)
    tree = Prism.parse(<<~RUBY).value
      class Shop
        has_many :accesses
        has_many :items, through: :accesses#{extra}
      end
      class Access
        #{endpoint}
      end
    RUBY
    modules = {}
    { "Shop" => %w[accesses items], "Access" => %w[item], "Item" => [] }.each do |name, readers|
      generated = "#{name}::GeneratedAssociationMethods"
      modules[name] = { "class" => true, "objects" => [name, generated, "ActiveRecord::Base"], "methods" => {} }
      modules[generated] = { "methods" => readers.to_h { [_1, []] } }
    end
    modules["Access"]["methods"]["item"] = [] if shadow
    Chain::Through.new(tree, modules).resolve("Shop", "items")
  end

  def test_intermediate
    assert_equal "Item", resolve
    assert_equal "Item", resolve(", source: :item")
    assert_equal :endpoint, resolve(shadow: true)
    assert_equal :outer, resolve(', source_type: "Item"')
    assert_equal :endpoint, resolve("", "belongs_to :item, polymorphic: true")
    assert_equal :endpoint, resolve("", "belongs_to :item; belongs_to :item")
    assert_equal :source, resolve(", source: :other")
  end
end
