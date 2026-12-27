# frozen_string_literal: true

require "test_helper"
require "sigfactory/rails/pending_associations"

class PendingAssociationsTest < Minitest::Test
  Association = Data.define(:name, :foreign_key, :macro, :model, :collection)
  Model = Data.define(:name, :associations, :aliases)
  MODELS = [Model.new("Item", [Association.new("order", "order_id", "belongs_to", "Target", false)], { "purchase_id" => "order_id" }),
            Model.new("Order", [Association.new("customer", "customer_id", "belongs_to", "Target", false)], {})].freeze

  def found(code, unknown: true)
    Sigfactory::PendingAssociations.found({ "edit.rb" => code }, MODELS, unknown:).keys
  end

  def test_pending_changes_to_a_saved_row
    calls = ["build_order", "create_order", "create_order!", "order = nil", "order_id = id", "purchase_id = id", "order_id ||= id", "write_attribute(:order_id, id)",
             "public_send(:order=, other)", "update(order_id: id)", "update!('order_id' => id)", "attributes = {order: other}",
             "assign_attributes(order: nil)", "update_column(:order_id, id)", "update_columns(order_id: id)",
             "assign_attributes(params.require(:item).permit(:order_id))", "update_attribute(:order, other)"]
    calls.product(["item", "other = item; other"]).each do |call, receiver|
      text = "#{receiver}.#{call}"
      assert_equal ["Item#order"], found(text), text
    end
    ["item[:order_id] = nil", "item.order_id, n = data", "item['order_id'] ||= id", "params.permit(:order_id)"].each do |text|
      assert_equal ["Item#order"], found(text), text
    end
  end

  def test_a_key_write_and_a_later_build_have_different_effects
    targets = {}
    files = { "key.rb" => "item.order_id = nil" }
    assert_equal({ "Item#order" => "key.rb" }, Sigfactory::PendingAssociations.found(files, MODELS, targets:))
    assert_empty targets
    files["build.rb"] = "other = item; other.build_order"
    assert_equal({ "Item#order" => "key.rb" }, Sigfactory::PendingAssociations.found(files, MODELS, targets:))
    assert_equal({ "Item#order" => "build.rb" }, targets)
  end

  def test_nested_assignment_can_build_an_unsaved_target
    calls = ["order_attributes = attrs", "assign_attributes(order_attributes: attrs)",
             "attributes = {order_attributes: attrs}", 'assign_attributes("order_attributes" => attrs)',
             "assign_attributes(params.permit(order_attributes: [:customer_id]))"]
    calls.product(["item", "other = item; other"]).each do |call, receiver|
      targets = {}
      files = { "form.rb" => "#{receiver}.#{call}" }
      assert_equal ["Item#order"], Sigfactory::PendingAssociations.found(files, MODELS, targets:).keys
      assert_equal({ "Item#order" => "form.rb" }, targets)
    end
  end

  def test_direct_keys_and_unresolved_forms
    ["item.order", "item.order_id == id", "item.update(sku: 'new')", "item.assign_attributes({})",
     "params.permit(:id)", "item[:notes] = text", "item.order_number = 1", "# item.order = nil"].each do |text|
      assert_empty found(text), text
    end
    ["item.update(attrs)", "item.attributes = attrs", "item.assign_attributes(**data)", "item.update(key => nil)"].each do |text|
      assert_equal %w[Item#order Order#customer], found(text), text
      assert_empty found(text, unknown: false), text
    end
  end
end
