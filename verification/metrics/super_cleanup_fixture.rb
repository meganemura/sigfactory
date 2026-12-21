# frozen_string_literal: true

require_relative "../lean/selector_replay"

class RescueParent
  def run(packet) = packet.last
end

class RescueChild < RescueParent
  attr_reader :first

  def initialize(old, locked)
    @first = 1
    @field = old unless old == :absent
    freeze if locked
  end

  def run(x, lock)
    @field ||= compute(x, lock)
    super([@first, @field, 2])
  end

  def compute(x, lock)
    @first = x
    raise ArgumentError unless lock
    freeze
    3
  end
end
