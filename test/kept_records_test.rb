# frozen_string_literal: true

require "test_helper"
require "sigfactory/facts"
require "sigfactory/rails/kept_records"
require "sigfactory/refusals/kept_in_memory"

# Which collections a text fills with records that have no row yet, and how a
# check reads the signatures that say so.
class KeptRecordsTest < Minitest::Test
  Association = Data.define(:name, :model, :collection, :extended, :extensions)
  Model = Data.define(:name, :associations, :scopes)

  def models(extended: false)
    items = Association.new("line_items", "LineItem", true, extended, [])
    notes = Association.new("notes", "Note", true, false, [])
    [Model.new("Order", [items, notes], ["recent"]), Model.new("LineItem", [Association.new("order", "Order", false, false, [])], [])]
  end

  def found(*texts, **) = Sigfactory::KeptRecords.found(texts.each_with_index.to_h { |text, i| ["file#{i}.rb", text] }, models(**)).keys

  def test_a_call_that_adds_a_record
    ["order.line_items.build", "order.line_items << item", "order.line_items.where(sku: 1).build", "order.line_items.recent.new",
     "order&.line_items&.push(item)", "order.public_send(:line_items).build", "order.line_items.public_send(:build)",
     "order.line_items = items", "order.line_items += [item]", "order.line_items.find_or_create_by(sku: 1)",
     "Order.new(line_items: [item])", "order.update(line_items_attributes: rows)", "params.permit(line_items_attributes: [:sku])"].each do |text|
      assert_equal ["Order#line_items"], found(text), text
    end
  end

  def test_a_collection_under_another_name
    ["rows = order.line_items; same = rows; same.build", "@rows = order.line_items\ndef add = @rows.build",
     "def rows = @order.line_items\ndef add = rows.build", "def add(rows) = rows.build\nadd(order.line_items)",
     "def add(to:) = to.build\nadd(to: order.line_items)", "def add(*all) = all.each { |one| one.build }\nadd(order.line_items)",
     "order.line_items.tap { |rows| rows.build }", "order.line_items.tap { it.build }", "def lent = yield(line_items)\nlent { |rows| rows.build }",
     "alias entries line_items\ndef add = entries.build", "(order.line_items if open).build",
     "class Adder\n  def initialize(rows) = @rows = rows\n  def add = @rows.build\nend\nAdder.new(order.line_items)",
     "a, b = order.line_items, 1\na.build"].each do |text|
      assert_equal ["Order#line_items"], found(text), text
    end
  end

  def test_the_parts_may_stand_in_two_files
    assert_equal ["Order#line_items"], found("def add(rows) = rows.build", "add(order.line_items)")
  end

  def test_a_declaration_that_fills_a_collection
    ["accepts_nested_attributes_for :line_items", "belongs_to :order, inverse_of: :line_items",
     "config.active_record.automatically_invert_plural_associations = true"].each do |text|
      assert_includes found(text), "Order#line_items", text
    end
    assert_empty found("config.active_record.automatically_invert_plural_associations = false")
  end

  def test_a_method_of_an_extension_fills_what_it_extends
    text = "module Adding\n  def add = build\nend"
    assert_equal ["Order#line_items"], found(text, extended: true)
    assert_empty found(text)
  end

  def test_what_adds_no_record
    ["order.line_items.last!", "order.line_items.each { |row| row.sku }", "LineItem.new(order: order)", "order.line_items = []",
     "rows = order.line_items\nother = []\nother << 1", "order.line_items.count", "names << order.line_items.first!.sku",
     "# order.line_items.build"].each do |text|
      assert_empty found(text), text
    end
  end

  def test_a_check_reads_a_signature_as_a_loaded_record_gives_it
    text = <<~RBS
      class LineItem
        %a{pure} def order: () -> (::Order & ::Order::_Unsaved)?
        def rows: () -> ::LineItem::ActiveRecord_Associations_UnsavedCollectionProxy
      end
    RBS
    assert_equal <<~RBS, Sigfactory::KeptInMemory.loaded(text, { "LineItem#order" => "::Order" })
      class LineItem
        %a{pure} def order: () -> ::Order
        def rows: () -> ::LineItem::ActiveRecord_Associations_CollectionProxy
      end
    RBS
    assert_nil Sigfactory::KeptInMemory.loaded("class LineItem\n  def order: () -> ::Order\nend\n", { "Order#line_items" => "::Order" })
  end

  def test_a_check_reads_the_readers_beside_the_model_the_same_way
    ["interface ::LineItem::_Record", "module ::LineItem::GeneratedAssociationMethods"].each do |opened|
      written = ->(type) { "#{opened}\n  %a{pure} def order: () -> #{type}\nend\n" }
      assert_equal written["::Order"], Sigfactory::KeptInMemory.loaded(written["(::Order & ::Order::_Unsaved)?"], { "LineItem#order" => "::Order" }), opened
    end
  end

  def test_a_check_keeps_the_nil_of_a_record_that_is_not_saved
    text = <<~RBS
      class ::LineItem
        %a{pure} def order: () -> (::Order & ::Order::_Unsaved)?
        %a{pure} def coupon: () -> (::Coupon & ::Coupon::_Unsaved)?
      end
      interface ::LineItem::_Unsaved
        %a{pure} def id: () -> ::Integer?
      end
    RBS
    assert_equal <<~RBS, Sigfactory::KeptInMemory.loaded(text, { "LineItem#order" => "::Order", "LineItem#coupon" => "::Coupon?" })
      class ::LineItem
        %a{pure} def order: () -> ::Order
        %a{pure} def coupon: () -> ::Coupon?
      end
      interface ::LineItem::_Unsaved
        %a{pure} def order: () -> ::Order?
        %a{pure} def id: () -> ::Integer?
      end
    RBS
    said = text.sub("%a{pure} def id: () -> ::Integer?", "%a{pure} def order: () -> ::Order?")
    assert_equal 2, Sigfactory::KeptInMemory.loaded(said, { "LineItem#order" => "::Order" }).to_s.scan("def order:").size
  end

  def test_a_place_that_is_only_wider_takes_the_value
    wider = "::Array[(::LineItem & ::LineItem::_Unsaved)]"
    message = ->(given, expected) { "Cannot allow method body have type `#{given}` because declared as type `#{expected}`" }
    assert Sigfactory::KeptInMemory.wider?(message["::Array[::LineItem]", wider])
    refute Sigfactory::KeptInMemory.wider?(message["::Array[::Order]", wider])
    one = "((::LineItem & ::LineItem::_Unsaved) | nil)"
    ["::LineItem", "(::LineItem | nil)", "nil"].each { assert Sigfactory::KeptInMemory.wider?(message[_1, one]), _1 }
    ["::Order", "(::LineItem | ::Order)", "::Array[::LineItem]"].each { refute Sigfactory::KeptInMemory.wider?(message[_1, one]), _1 }
    refute Sigfactory::KeptInMemory.wider?(message["::LineItem", "(::LineItem | nil)"])
    refute Sigfactory::KeptInMemory.wider?(message["::Array[::Order]", "::Array[::LineItem]"])
    refute Sigfactory::KeptInMemory.wider?("Type `::Order` does not have method `skuu`")
  end
end
