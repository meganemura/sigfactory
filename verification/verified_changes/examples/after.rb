# frozen_string_literal: true

class Preference
  def flag(x) = x || false
  def disabled(x) = !flag(x)
  def missing(x) = flag(x).nil?
  def publish(x) = notify(flag(x))
end
