# frozen_string_literal: true

require_relative "puzzle"
require_relative "source"
require_relative "../input"

module Chain
  class Backbone < Puzzle
    def step(table, external)
      graph.rows.to_h do |id, edges|
        seed = edges.any?(&:stop) ? external : 0
        [id, @inputs.fetch(id).reduce(seed | literals.fetch(id)) { |m, k| m | table.fetch(k) }]
      end
    end

    def witness(external)
      table = literals
      loop do
        following = step(table, external)
        return table if table == following
        table = following
      end
    end

    def audit
      raise "Invalid maximum" unless step(upper, @full) == upper
      minimum, a, b = [0, mask("nil"), mask("false")].map { witness(_1) }
      raise "Incomplete bounds" unless minimum.all? { |k, v| (a[k] & b[k]) == v && ((a[k] | b[k]) & ~upper[k]).zero? }
      stable, flexible = upper.keys.partition { |k| minimum[k] == upper[k] }
      { fixed: stable.map { group(upper[_1]) }.tally, alternatives: flexible.size,
        nonempty_pair: flexible.count { a[_1] != b[_1] },
        empty_slots: [a, b, upper].map { _1.values.count(0) },
        common_atoms: flexible.count { minimum[_1].positive? },
        formerly_equal: flexible.count { lower[_1] == upper[_1] } }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Source.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  p Chain::Backbone.new(scan.build).audit
end
