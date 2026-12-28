# frozen_string_literal: true

# Loaded as Shop test source by DraftHelpersShopTest. Only check-hand
# installs the temporary helper signatures that this example exercises.
require "test_helper"

module Labels
  def count = "ok"
  def missing = "ok"
end

module WithLabels
  def setup
    super
    extend Labels
  end
end

class ExtendedMeterTest < ActiveSupport::TestCase
  include WithLabels

  def count = 12
  def missing = nil

  test "labels" do
    ParcelMeter.label(count)
    ParcelMeter.label(missing)
  end
end
