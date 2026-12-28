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

class SentMeterTest < ActiveSupport::TestCase
  def setup
    super
    public_send(:extend, Labels)
  end

  def count = 12
  def missing = nil

  test "sent" do
    ParcelMeter.label(count)
    ParcelMeter.label(missing)
  end
end

class BoundMeterTest < ActiveSupport::TestCase
  def setup
    super
    method(:extend).call(Labels)
  end

  def count = 12
  def missing = nil

  test "bound" do
    ParcelMeter.label(count)
    ParcelMeter.label(missing)
  end
end
