# frozen_string_literal: true

require "test_helper"
require "sigfactory/refusals/calendar_writes"

class CalendarWritesTest < Minitest::Test
  def diagnostics(body)
    text = "class Probe\n  def run(order, number)\n#{body}  end\nend\n"
    rbs = "class Probe\n  def run: (Order, Integer) -> untyped\nend\n"
    Probe.project(text, rbs: rbs, facts: Shop.facts, app: Shop.app_signatures) do |project|
      project.diagnostics
      Sigfactory::CalendarWrites.of({ "app/probe.rb" => text }, project.calls, Shop.facts)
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
