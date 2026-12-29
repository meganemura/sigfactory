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

  def test_a_numeric_key_read_does_not_always_mean_a_numeric_write_is_safe
    call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name: "assign_attributes", kind: "typed", receiver: "lvar",
      receiver_type: "(::Order & ::Order::_Unsaved)", reached: ["::Order::_Unsaved#assign_attributes"],
      arguments: [], keywords: { "placed_at" => "::Integer" }, spread: nil, gives: nil)
    order = Shop.facts.model("Order")
    key = order.attributes.find { _1.name == "placed_at" }
    check = lambda do |attribute|
      model = order.with(primary_key: "placed_at", attributes: [attribute])
      Sigfactory::CalendarWrites.of({ "a.rb" => "order.assign_attributes(placed_at: 3)" }, [call], Shop.facts.with(models: [model]))
    end
    assert_equal 1, check.call(key.with(reads: "#{key.reads} | ::Integer | nil")).size
    assert_empty check.call(key.with(reads: "#{key.reads} | ::Integer", writes: "#{key.writes} | ::Integer"))
  end
  def test_integer_calendar_keys_still_refuse_other_numeric_values
    model = Shop.facts.model("Order")
    key = model.attributes.find { _1.name == "placed_at" }
    key = key.with(reads: "#{key.reads} | ::Integer", writes: "#{key.writes} | ::Integer")
    facts = Shop.facts.with(models: [model.with(primary_key: "placed_at", attributes: [key])])
    found = diagnostics(<<~RUBY, facts)
      order[:placed_at] = 3
      order[:placed_at] = 1.5
      order[:placed_at] = :east
      order[:placed_at] = true
      Order.select("3 AS placed_at")
      Order.select("1.5 AS placed_at")
      order[:placed_at] ||= 3
      order[:placed_at] ||= 1.5
      Order.select("9223372036854775807 AS placed_at")
      Order.select("9223372036854775808 AS placed_at")
      Order.select("-9223372036854775808 AS placed_at")
      Order.select("-9223372036854775809 AS placed_at")
    RUBY
    assert_equal [4, 5, 6, 8, 10, 12, 14], found.map(&:line).sort
  end
end
