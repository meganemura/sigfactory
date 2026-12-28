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
