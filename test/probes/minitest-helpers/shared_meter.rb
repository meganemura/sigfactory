# frozen_string_literal: true

require "test_helper"

class SharedMeterTest < ActiveSupport::TestCase
  def count = 12
  def missing = nil
  test "shared setup" do
    ParcelMeter.label(count)
    ParcelMeter.label(missing)
  end
end
