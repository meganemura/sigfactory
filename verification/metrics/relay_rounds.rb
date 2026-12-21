# frozen_string_literal: true

# Load only in an isolated experimental gem run. Emit aggregate counts.
require "sigfactory/yield_inputs"

module RelayRounds
  def decide(sites, results, calls, blocks)
    decision = super
    rows = calls.group_by { [_1.path, _1.line, _1.name] }
    prior = @relay_previous
    current = blocks.sort.map do |key|
      [key, rows.fetch(key, []).map { |r| [r.kind, r.receiver_type, r.reached.dup] }]
    end
    warn "relay keys=#{blocks.size} rows=#{current.sum { _2.size }} typed=#{current.count { _2.one? && _2.first.first == 'typed' }} inputs=#{decision.size} same_inputs=#{prior && prior.last == decision} same_rows=#{prior && prior.first == current}"
    @relay_previous = [current, decision.dup]
    decision
  end
end

Sigfactory::YieldInputs.singleton_class.prepend(RelayRounds)
