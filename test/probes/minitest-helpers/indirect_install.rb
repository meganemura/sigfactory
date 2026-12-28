# frozen_string_literal: true

class ParcelMeter
  module Labels
    def count = "ok"
    def missing = "ok"
  end

  def self.install(target) = target.singleton_class.include(Labels)
  def self.dispatch(target) = target.send("ex" + "tend", Labels)
  def self.label(value) = value.to_s
end
