# frozen_string_literal: true

require "test_helper"

class AppExtensionTest < ActiveSupport::TestCase
  def count = 12
  def missing = nil

  test "application installs helpers" do
    ParcelMeter.install(self)
    ParcelMeter.label(count)
    ParcelMeter.label(missing)
  end
end

class PassedMeterTest < ActiveSupport::TestCase
  def count = 12
  def missing = nil

  test "identity" do
    ParcelMeter.install(itself)
    ParcelMeter.label(count)
    ParcelMeter.label(missing)
  end

  test "yielded receiver" do
    tap { |target| ParcelMeter.install(target) }
    ParcelMeter.label(count)
    ParcelMeter.label(missing)
  end

  test "yield self" do
    yield_self { |target| ParcelMeter.install(target) }
    ParcelMeter.label(count)
    ParcelMeter.label(missing)
  end

  test "returned receiver" do
    ParcelMeter.install(tap {})
    ParcelMeter.label(count)
    ParcelMeter.label(missing)
  end

  test "returned block parameter" do
    ParcelMeter.install(yield_self { _1 })
    ParcelMeter.label(count)
    ParcelMeter.label(missing)
  end

  test "element" do
    ParcelMeter.install([itself].first)
    ParcelMeter.label(count)
    ParcelMeter.label(missing)
  end

  test "fallback" do
    ParcelMeter.install(itself || nil)
    ParcelMeter.label(count)
    ParcelMeter.label(missing)
  end
end
