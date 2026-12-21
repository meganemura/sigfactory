# frozen_string_literal: true

require_relative "../lean/selector_replay"

class WriteParent
  def run(items)
    @events << :parent
    items
  end
end

class WriteChild < WriteParent
  def initialize(old, events, mode)
    @field = old unless old == :absent
    @events = events
    @mode = mode
    freeze if mode == :frozen
  end

  def compute(value)
    @events << :rhs
    freeze if @mode == :during
    raise ArgumentError if value == :raise
    value
  end

  def run(value)
    @field ||= compute(value)
    super([1, @field, 2])
  end
end

terms = { nil => ".nil_", false => ".false_", 0 => "(.other 0)", "" => "(.string 0)",
          1 => "(.other 1)", 2 => "(.other 2)" }
cell = ->(v) { %i[absent raise].include?(v) ? "none" : "(some #{terms.fetch(v)})" }
lines = ["import SuperOrWrite", "open Sigfactory.SuperOrWrite"]
counts = Hash.new(0)
inputs = [nil, false, 0, ""]
(inputs + [:absent]).product(inputs + [:raise], %i[open frozen during]).each do |old, rhs, mode|
  events = []
  obj = WriteChild.new(old, events, mode)
  packet = "none"
  begin
    items = obj.run(rhs)
    packet = "(some [#{items.map { |item| terms.fetch(item) }.join(',')}])"
    counts[:entered] += 1
  rescue FrozenError
    events << :frozen
    counts[:frozen] += 1
  rescue ArgumentError
    raise unless rhs == :raise
    counts[:raised] += 1
  end
  stored = obj.instance_variable_defined?(:@field) ? obj.instance_variable_get(:@field) : :absent
  trace = events.map { |e| ".#{e}" }.join(",")
  lines << "#guard run #{cell.call(old)} #{cell.call(rhs)} #{mode != :open} (.other 1) (.other 2) == " \
           "([#{trace}], #{cell.call(stored)}, #{packet})"
end
SelectorReplay.verify(lines)
puts counts.inspect
