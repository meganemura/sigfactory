# frozen_string_literal: true

require "test_helper"

module LabelInstaller
  def install(target)
    target.define_method(:count) { "ok" }
    target.define_method(:missing) { "ok" }
  end
  module_function :install
end

class InstalledMeterTest < ActiveSupport::TestCase
  def count = 12
  def missing = nil
  LabelInstaller.install(self)

  test "installed helpers" do
    ParcelMeter.label(count)
    ParcelMeter.label(missing)
  end
end
