# frozen_string_literal: true

require_relative "captured_formal"

module Chain
  class MixedLimits
    def self.gate(data, runs)
      data.zip(runs).map do |(g,ids,extra,fees,missing,groups),run|
        copy = Graph.new
        copy.rows.merge!(g.rows)
        checks = fees.dup
        groups.each do |id,kind|
          next unless kind == :multiple
          stops = run.first.rows.fetch(id).filter_map(&:stop)
          copy.rows[id] = g.rows.fetch(id).reject(&:stop)
          copy.add(id, :grant, literal: :available)
          next unless stops.intersect?(%i[complex_call external_call receiver])
          key = "review:mixed:" + id.split("(",2).first
          copy.add(key, :review, stop: :outside) if checks.add?(key)
          copy.add(id, :gate, source: key)
        end
        [copy, ids, extra, checks, missing, {}]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::CapturedFormal.gather(*_1) }
  data = Chain::PaidLimits.prepare(runs)
  gated = Chain::MixedLimits.gate(data,runs)
  Chain::PaidLimits.report(data, { mixed: Chain::PaidLimits.measure(gated,nil) }, pairs.map(&:last))
end
