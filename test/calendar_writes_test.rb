# frozen_string_literal: true

require "test_helper"
require "sigfactory/refusals/calendar_writes"

class CalendarWritesTest < Minitest::Test
  def diagnostics(body, facts = Shop.facts)
    text = "class Probe\n  def run(order, number)\n#{body}  end\nend\n"
    rbs = "class Probe\n  def run: (Order, Integer) -> untyped\nend\n"
    Probe.project(text, rbs: rbs, facts: Shop.facts, app: Shop.app_signatures) do |project|
      project.diagnostics
      Sigfactory::CalendarWrites.of({ "app/probe.rb" => text }, project.calls, facts)
    end
  end

  def test_public_id_writes_follow_the_key_but_direct_column_updates_do_not
    models = Shop.facts.models.map { |m| m.name == "Order" ? m.with(primary_key: "placed_at") : m }
    body = <<~RUBY
      order[:id] = 23
      order.write_attribute("id", number)
      order.update_attribute(:id, 23)
      order.update_attribute!(:id, 23)
      order._write_attribute("id", 23)
      order.update_column(:id, 23)
      Order.select("23 AS id")
      order[:id] ||= 23
    RUBY
    assert_empty diagnostics(body)
    found = diagnostics(body, Shop.facts.with(models: models))
    assert_equal [3, 4, 5, 6, 10], found.map(&:line).sort
    assert found.all? { _1.message.include?("Order#placed_at") }
  end

  def test_a_public_alias_can_redirect_only_when_rails_writes_the_attribute
    model = Shop.facts.model("Order").with(primary_key: "placed_at", aliases: { "legacy" => "id" }, replaced: {})
    writer = Sigfactory::CalendarWrites
    assert_equal "placed_at", writer.destination(model, "legacy", "write_attribute")
    assert_equal "id", writer.destination(model, "legacy", "update_column")
    custom = model.with(replaced: { "update_columns" => "Custom" })
    assert_equal "legacy", writer.destination(custom, "legacy", "update_column")
    assert_equal "placed_at", writer.destination(custom, "placed_at", "update_column")
    assert_equal "id", writer.destination(model, "id", "_write_attribute")
    assert_equal "placed_at", writer.destination(model, "id", "assign_attributes")
    assert_equal "id", writer.destination(model.with(replaced: { "id=" => "Custom" }), "id", "assign_attributes")
    %w[[]= write_attribute].each do |name|
      custom = model.with(replaced: { name => "Custom" })
      assert_equal "id", writer.destination(custom, "id", "[]=")
      assert_equal "placed_at", writer.destination(custom, "id", "assign_attributes")
    end
    %w[sanitize_for_mass_assignment _assign_attributes _assign_attribute].each do |name|
      custom = model.with(replaced: { name => "Custom" })
      assert_equal "id", writer.destination(custom, "id", "assign_attributes")
      assert_equal "id", writer.destination(custom, "id", "attributes=")
      assert_equal "placed_at", writer.destination(custom, "id", "update_attribute")
      assert_equal "placed_at", writer.destination(custom, "placed_at", "attributes=")
    end
    custom = model.with(replaced: { "_write_attribute" => "Custom" })
    assert_equal "id", writer.destination(custom, "id", "update_attribute")
    assert_equal "placed_at", writer.destination(custom, "id", "[]=")
  end

  def test_an_override_can_forward_direct_calendar_writes
    models = Shop.facts.models.map do |model|
      model.name == "Order" ? model.with(replaced: { "write_attribute" => "Audit" }) : model
    end
    rows = diagnostics(<<~RUBY, Shop.facts.with(models: models))
      order[:placed_at] = 41
      order[:placed_at] ||= 42
      order[:placed_at] &&= 43
    RUBY
    assert_equal [3, 4, 5], rows.map(&:line).sort
  end

  def test_later_splats_can_replace_a_numeric_key_before_assignment
    body = <<~RUBY
      safe = { id: Time.now }
      order.attributes = { id: 46, **safe }
      order.attributes = { **safe, id: 46 }
      order.attributes = { id: 46 }
      order.attributes = { id: Time.now }
      order.attributes = { "id" => 46, **{"id" => Time.now} }
      order.attributes = { id: 46, **{id: Time.now} }
      order.attributes = { id: 46, **{placed_at: Time.now} }
      order.attributes = { id: 46, **{total: 12} }
      extra = { total: 12 }
      order.attributes = { placed_at: 46, **extra }
      order.attributes = { placed_at: 46, **{placed_at: 47} }
      order.attributes = { placed_at: 46, "total".to_sym => 12 }
      order.attributes = { placed_at: 46, **{"placed_at" => number} }
      order.attributes = { id: Time.now, "id" => Time.now, **{id: 46} }
      order.attributes = { **{placed_at: 46}, **{placed_at: Time.now} }
    RUBY
    models = Shop.facts.models.map { |m| m.name == "Order" ? m.with(primary_key: "placed_at") : m }
    assert_equal [5, 6, 11, 13, 14, 15, 16], diagnostics(body, Shop.facts.with(models: models)).map(&:line).sort
  end

  def test_replacing_a_hash_value_preserves_the_first_assignment_slot
    body = <<~RUBY
      safe = { id: Time.now }
      order.attributes = { **safe, "id" => Time.now, id: 46 }
      order.attributes = { **{id: Time.now}, "id" => Time.now, id: 46 }
      order.attributes = { **safe, placed_at: Time.now, id: 46 }
      order.attributes = { **safe, id: 46 }
      order.attributes = { id: 46, **safe }
      order.attributes = { id: 46 }
      order.attributes = { "id" => Time.now, id: 46 }
      order.attributes = { placed_at: Time.now, id: 46 }
      order.attributes = { **{}, placed_at: Time.now, id: 46 }
      order.attributes = { **{id: Time.now, placed_at: Time.now}, id: 46 }
    RUBY
    models = Shop.facts.models.map { |m| m.name == "Order" ? m.with(primary_key: "placed_at") : m }
    assert_equal [7, 9, 10, 11, 12], diagnostics(body, Shop.facts.with(models: models)).map(&:line).sort
  end

  def test_multipart_dates_are_assigned_last
    body = <<~RUBY
      order.attributes = { id: 46, "placed_at(1i)" => "" }
      order.attributes = { "placed_at(1i)" => "2025", "placed_at(2i)" => "1", "placed_at(3i)" => "2", id: 46 }
      order.attributes = { **{"stamp(1i)" => ""}, id: 46 }
      order.assign_attributes(id: 46, **{"placed_at(1i)" => ""})
      order.attributes = { "updated_at(1i)" => "", id: 46 }
      parts = { "placed_at(1i)" => "" }
      order.attributes = { **parts, id: 46 }
      order.attributes = { **{**parts}, id: 46 }
      order.attributes = { "placed_at(1i)".dup => "", id: 46 }
      safe = { id: Time.now }
      order.attributes = { **safe, id: 46 }
      captured = {}
      fill = -> { captured.merge!(parts) }
      captured = {}
      fill.call
      order.attributes = { **captured, id: 46 }
      captured = {}
      order.attributes = { **captured, id: 46 }
      safe.merge!(parts)
      order.attributes = { **safe, id: 46 }
    RUBY
    order = Shop.facts.model("Order").with(primary_key: "placed_at", aliases: { "stamp" => "placed_at" })
    assert_equal [7, 13, 20], diagnostics(body, Shop.facts.with(models: [order])).map(&:line)
  end

  def test_a_yield_can_modify_a_local_using_an_earlier_binding
    body = <<~RUBY
      ctx = binding
      parts = {}
      yield ctx
      order.attributes = { **parts, id: 46 }
      order.attributes = { id: 47 }
    RUBY
    order = Shop.facts.model("Order").with(primary_key: "placed_at")
    assert_equal [7], diagnostics(body, Shop.facts.with(models: [order])).map(&:line)
  end

  def test_binding_can_change_a_hash_through_its_local_name
    body = <<~RUBY
      parts = {}
      binding.local_variable_get(:parts).merge!("placed_at(1i)" => "")
      order.attributes = { **parts, id: 46 }
      order.attributes = { id: 47 }
    RUBY
    order = Shop.facts.model("Order").with(primary_key: "placed_at")
    assert_equal [6], diagnostics(body, Shop.facts.with(models: [order])).map(&:line)
  end

  def test_a_generated_id_alias_can_answer_the_public_setter
    body = <<~RUBY
      order.attributes = { id: 46 }
      order.assign_attributes("id" => 47)
      order.update_attribute(:id, 48)
      order[:id] = 49
      order[:placed_at] = 50
    RUBY
    order = Shop.facts.model("Order").with(primary_key: "placed_at", aliases: { "id" => "total" })
    assert_equal [7], diagnostics(body, Shop.facts.with(models: [order])).map(&:line)
  end

  def test_other_writers_can_set_the_same_key_and_calls_can_expose_locals
    body = <<~RUBY
      slot = Slot.new
      order.attributes = { id: 46, slot: slot }
      order.attributes = { "id" => 47, "slot" => slot }
      order.attributes = { id: 48, **{slot: slot} }
      parts = {}
      send(:eval, 'parts[:attributes] = {placed_at: Time.now}')
      order.attributes = { **parts, id: 50 }
      order.attributes = { id: 51 }
      order.attributes = { placed_at: 52 }
    RUBY
    order = Shop.facts.model("Order").with(primary_key: "placed_at")
    assert_equal [10, 11], diagnostics(body, Shop.facts.with(models: [order])).map(&:line).sort
  end

  def test_nested_attributes_can_set_the_key_again
    body = <<~RUBY
      order.attributes = { id: 46, attributes: { placed_at: Time.now } }
      order.attributes = { attributes: { id: Time.now }, id: 47 }
      order.attributes = { "attributes" => { "placed_at" => Time.now }, "id" => 48 }
      order.attributes = { id: 49, **{attributes: { id: Time.now }} }
      order.attributes = { id: 50 }
      order.attributes = { placed_at: 51 }
      order.attributes = { id: 52, stamp: Time.now }
    RUBY
    order = Shop.facts.model("Order").with(primary_key: "placed_at", replaced: { "stamp=" => "Custom" })
    assert_equal [7, 8], diagnostics(body, Shop.facts.with(models: [order])).map(&:line).sort
  end

  def test_hash_values_are_assigned_after_ordinary_writes
    body = <<~RUBY
      parts = { 1 => 2025, 2 => 1, 3 => 2 }
      order.attributes = { placed_at: { 1 => 2025, 2 => 1, 3 => 2 }, id: 46 }
      order.attributes = { placed_at: parts, id: 46 }
      order.attributes = { "id" => parts, id: 46 }
      order.attributes = { **{stamp: parts}, id: 46 }
      order.attributes = { id: 46, placed_at: parts }
      order.attributes = { placed_at: Time.now, id: 46 }
      order.attributes = { id: 46 }
      order.attributes = { **{id: parts}, id: 46 }
    RUBY
    order = Shop.facts.model("Order").with(primary_key: "placed_at", aliases: { "stamp" => "placed_at" })
    assert_equal [9, 10, 11], diagnostics(body, Shop.facts.with(models: [order])).map(&:line).sort
  end

  def test_an_alias_of_the_key_can_write_after_id
    body = <<~RUBY
      safe = { id: Time.now }
      order.attributes = { **safe, stamp: Time.now, id: 46 }
      order.attributes = { id: 46, stamp: Time.now }
      order.attributes = { id: 46, **{stamp: Time.now} }
      order.attributes = { stamp: Time.now, id: 46 }
      order.attributes = { id: 46, label: Time.now }
    RUBY
    order = Shop.facts.model("Order").with(primary_key: "placed_at", aliases: { "stamp" => "placed_at", "label" => "note" })
    assert_equal [7, 8], diagnostics(body, Shop.facts.with(models: [order])).map(&:line).sort
  end

  def test_dates_and_times_retain_numbers_from_writes_and_projections
    found = diagnostics(<<~RUBY)
      c = Coupon.new
      c[:expires_on] = 123
      o = Order.new
      o.write_attribute("placed_at", number)
      order.update_column(:placed_at, 123)
      order.update_attribute(:placed_at, 123)
      order.update_attribute!(:placed_at, 123)
      order._write_attribute("placed_at", 123)
      Coupon.select("123 AS expires_on")
      Order.select("123 as placed_at")
      order[:placed_at] = Object.new
      order[:placed_at] = Float::INFINITY
    RUBY
    assert_equal [4, *6..14], found.map(&:line).sort
    assert_includes found.find { _1.line == 4 }.message, "Coupon#expires_on"
    assert_includes found.find { _1.line == 6 }.message, "Order#placed_at"
  end

  def test_an_unsaved_forwarder_can_accept_a_keyword_the_model_rejects
    text = "order.assign_attributes(placed_at: 123)"
    call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name: "assign_attributes", kind: "typed", receiver: "lvar",
      receiver_type: "(::Order & ::Order::_Unsaved)", reached: ["::Order::_Unsaved#assign_attributes"],
      arguments: [], keywords: { "placed_at" => "::Integer" }, spread: nil, gives: nil)
    check = ->(row) { Sigfactory::CalendarWrites.of({ "a.rb" => text }, [row], Shop.facts) }
    assert_equal 1, check.call(call).size
    assert_empty check.call(call.with(kind: "error"))
    assert_empty check.call(call.with(reached: ["::Other#assign_attributes"]))
    assert_empty check.call(call.with(keywords: { "placed_at" => "::Time" }))
  end

  def test_literal_hashes_and_conditional_writes_keep_their_keys
    text = <<~RUBY
      c.assign_attributes({expires_on: 123})
      c.assign_attributes("expires_on" => 123)
      c[:expires_on] ||= 123
      c[:expires_on] ||= nil
      c[:percent] ||= 123
      c.assign_attributes({"expires_on" => nil})
      c[:expires_on]
    RUBY
    calls = text.lines.map.with_index(1) do |line, number|
      index = line.start_with?("c[")
      method = index ? "[]" : "assign_attributes"
      target = index ? "::ActiveRecord::AttributeMethods#[]" : "::Coupon::_Unsaved#assign_attributes"
      Sigfactory::Parameters::Call.new(path: "a.rb", line: number, name: method, kind: "typed", receiver: "lvar",
        receiver_type: "(::Coupon & ::Coupon::_Unsaved)", reached: [target], arguments: [], keywords: {}, spread: nil, gives: nil)
    end
    found = Sigfactory::CalendarWrites.of({ "a.rb" => text }, calls, Shop.facts)
    assert_equal [1, 2, 3], found.map(&:line).sort
  end

  def test_valid_casts_other_columns_and_unrelated_receivers
    assert_empty diagnostics(<<~RUBY)
      order[:placed_at] = Time.now
      order.write_attribute(:placed_at, Date.today)
      order[:placed_at] = Time.zone.now
      order.update_column(:placed_at, nil)
      order[:placed_at] = "2026-12-01"
      order[:customer_id] = number
      order[:expires_on] = number
      row = {}
      row[:placed_at] = number
      Order.select("123 AS total")
      Coupon.select("expires_on AS expires_on")
    RUBY
  end
end
