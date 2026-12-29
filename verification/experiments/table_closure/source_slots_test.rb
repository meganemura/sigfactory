# frozen_string_literal: true

require "minitest/autorun"
require_relative "source_slots"
require_relative "block_entries"

class SourceSlotsTest < Minitest::Test
  def scan(source)
    parsed = Prism.parse(source)
    assert parsed.success?
    audit = SourceSlots.new
    audit.visit(parsed.value, "app/shop.rb")
    audit
  end

  def test_different_receivers
    audit = scan(<<~RUBY)
      module Market
        class Shop
          def initialize(title, &action)
            @title = title
          end
          def self.open(title) = @default
          class << self
            def find(key) = @all[key]
          end
          def title = @title
        end
      end
    RUBY
    assert_equal 2, audit.sites.fetch("v:::Market::Shop@title").size
    assert_equal :constructor, audit.shapes.fetch("m:::Market::Shop#initialize")
    assert_equal "BlockParameterNode", audit.shapes.fetch("p:::Market::Shop#initialize(action)")
    assert_equal :singleton, audit.shapes.fetch("m:::Market::Shop.open")
    assert_includes audit.sites, "p:::Market::Shop#self.find(key)"
    assert_equal 2, audit.unresolved[:field_occurrence]
  end

  def test_block_entry_is_separate_from_call_shape
    audit = scan("class Shop; def buy(item, &action); action = item; end; end")
    row, = BlockEntries.entries(audit, {}, "3.4.13")
    assert_equal "p:::Shop#buy(action)", row[:id]
    assert_equal "::Proc | nil", row[:entry]
    assert_empty BlockEntries.entries(audit, { row[:id] => :known }, "3.4.13")
    assert_raises(RuntimeError) { BlockEntries.entries(scan("class Shop; def buy(&a); end; def buy(&a); end; end"), {}, "3.4.13") }
  end

  def test_unknown_self
    audit = scan("class Shop; def sell; items.each { @items }; end; end")
    assert_equal 1, audit.unresolved[:field_occurrence]
    refute_includes audit.sites, "v:::Shop@items"
  end
end
