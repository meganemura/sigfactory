# frozen_string_literal: true

class ParcelMeter
  module Labels
    def count = "ok"
    def missing = "ok"
  end

  def self.install(target) = target.extend(Labels)
  def self.label(value) = value.to_s
end
