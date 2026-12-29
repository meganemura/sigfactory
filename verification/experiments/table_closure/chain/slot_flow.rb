# frozen_string_literal: true

require_relative "call_shapes"

module Chain
  class SlotFlow
    CONDITIONS = %i[body_identity lexical_self dispatch all_calls field_identity
      after_initialization all_stores argument_binding binding_identity actual
      default assignment_result lexical_binding no_hidden_write exit_coverage
      ordinary_control post_state].freeze
    VALUES = {"nil"=>"NilClass","true"=>"TrueClass","false"=>"FalseClass",
      "::Symbol"=>"Symbol","::String"=>"String","::Integer"=>"Integer",
      "::Float"=>"Float"}.freeze

    # Sensitivity only: require exact bodies and complete caller/store coverage.
    def self.solve(graph)
      known = {}
      loop do
        before = known.size
        graph.rows.each do |key,edges|
          next if known.key?(key) || edges.empty? || !key.match?(/\A[mvp]:/)
          inputs = edges.map do |edge|
            next if edge.message || edge.stop || !(edge.requires - CONDITIONS).empty?
            value = VALUES[edge.literal]
            value ? Set[value] : known[edge.source]
          end
          known[key] = inputs.reduce(:|) if inputs.all?
        end
        return known if before == known.size
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::CallShapes.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  counts = Hash.new(0)
  groups = pairs.map.with_index do |pair,i|
    known = Chain::SlotFlow.solve(data[i].first)
    Chain::ReceiverFlow.groups(pair.last,data[i],runs[i]) do |request|
      key = request.first
      counts[[key ? key[0] : :expression,known.key?(key)]] += 1
      known.fetch(key) { scans[i].flow(request) }
    end
  end
  p counts
  Chain::ReceiverFlow.report(groups)
end
