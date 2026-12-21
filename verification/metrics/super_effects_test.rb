# frozen_string_literal: true

require_relative "../lean/selector_replay"

class EffectsParent
  def run(items) = items
end

class EffectsChild < EffectsParent
  def initialize(old, frozen)
    @first = 0
    @field = old unless old == :absent
    freeze if frozen
  end

  def compute(steps)
    steps.each do |op|
      case op
      when :freeze then freeze
      when :fail then raise ArgumentError
      else @first = op
      end
    end
    3
  end

  def run(steps)
    @field ||= compute(steps)
    super([@first, @field, 4])
  end
end

term = ->(n) { { nil => ".nil_", false => ".false_" }.fetch(n) { "(.other #{n})" } }
cell = ->(n) { n == :absent ? "none" : "(some #{term.call(n)})" }
lines = ["import SuperEffects", "open Sigfactory.SuperEffects"]
counts = Hash.new(0)
changed = 0
sequences = (0..2).flat_map { |n| [1, 2, :freeze, :fail].repeated_permutation(n).to_a }
[:absent, nil, false, 0].product([false, true], sequences).each do |old, frozen, steps|
  obj = EffectsChild.new(old, frozen)
  begin
    packet = obj.run(steps)
    outcome = ".sent [#{packet.map(&term).join(',')}]"
    counts[:sent] += 1
  rescue FrozenError
    outcome = ".frozen"
    counts[:frozen] += 1
  rescue ArgumentError
    outcome = ".raised"
    counts[:raised] += 1
  end
  first = obj.instance_variable_get(:@first)
  field = obj.instance_variable_defined?(:@field) ? obj.instance_variable_get(:@field) : :absent
  changed += 1 if !packet && first != 0
  ops = steps.map { |op| op.is_a?(Integer) ? ".put #{term.call(op)}" : ".#{op}" }
  lines << "#guard execute ⟨.other 0, #{cell.call(old)}, #{frozen}⟩ (.other 3) (.other 4) [#{ops.join(',')}] " \
           "== (⟨#{term.call(first)}, #{cell.call(field)}, #{obj.frozen?}⟩, #{outcome})"
end
SelectorReplay.verify(lines)
puts "#{counts.inspect}, #{changed} exceptions with changed first field"
