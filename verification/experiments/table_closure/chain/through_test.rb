# frozen_string_literal: true

require "minitest/autorun"
require_relative "through_options"

class ThroughTest < Minitest::Test
  def resolve(extra = "", endpoint = "belongs_to :item", shadow: false, scanner: Chain::Through, via: "")
    tree = Prism.parse(<<~RUBY).value
      class Shop
        has_many :accesses#{via}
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
    scanner.new(tree, modules).resolve("Shop", "items")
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

  def test_options
    scan = Chain::ThroughOptions
    assert_equal "Item", resolve(scanner: scan, via: ", autosave: true")
    assert_equal "Item", resolve(scanner: scan, via: ", -> { where(active: true) }, inverse_of: :shop")
    assert_equal :middle, resolve(scanner: scan, via: ", -> { Other.all }, inverse_of: :shop")
    assert_equal "Item", resolve(', class_name: "Item"', scanner: scan)
    assert_equal :mismatch, resolve(', class_name: "Shop"', scanner: scan)
    assert_equal :polymorphic, resolve(', source_type: "Item"', scanner: scan)
    poly = "belongs_to :item, polymorphic: true"
    assert_equal "Item", resolve(', source_type: "Item"', poly, scanner: scan)
    assert_equal :polymorphic, resolve(', source_type: dynamic', poly, scanner: scan)
    assert_equal :endpoint, resolve("", poly, scanner: scan)
  end

  def test_operations
    ops = ->(body) { Chain::ThroughOptions.operations(Prism.parse("-> { #{body} }").value.statements.body.first) }
    assert_equal %i[order where], ops.call('where(active: true).order("price")')
    assert_nil ops.call("Other.where(active: true)")
    assert_nil ops.call("where(**opts)")
    assert_nil ops.call("where(active: true).first")
  end
end
