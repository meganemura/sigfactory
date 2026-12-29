# frozen_string_literal: true

require_relative "entry_stores"

module Chain
  module FormalCapture
    CAPTURES = %i[rest_parameter_node keyword_rest_parameter_node block_parameter_node].freeze

    def self.partition(scan,open)
      groups = Hash.new { |h,k| h[k] = Set.new }
      scan.defs.each do |key,rows|
        next unless rows.one? && (params = rows.first.parameters)
        nodes = params.compact_child_nodes
        next unless nodes.any? { |node| CAPTURES.include?(node.type) }
        nodes.each do |node|
          next unless node.respond_to?(:name) && node.name
          id = scan.parameter_id(key,node.name)
          next unless open.include?(id)
          groups[[:ordinary,node.type]] << id unless CAPTURES.include?(node.type)
          groups[CAPTURES.include?(node.type) ? node.type : :sibling] << id
        end
      end
      groups
    end

    def self.report(data,roots,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      EntryStores.report(data,roots,projects) do |i,scan,_,kinds,known,_|
        graph,ids,_,_,missing = data[i]
        open = (ids - missing).to_set - known
        parts = partition(scan,open)
        captures = parts.values_at(*CAPTURES).reduce(Set.new,:|)
        model = Minimum.new(graph)
        parts[:extra] = (model.close(known | captures) & open) - captures
        parts[:shape_siblings] = parts[:sibling].select { |id| kinds[id] == :parameter_shape }
        parts.each { |label,keys| groups[label].merge(keys.map { |id| [i,id] }) }
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |label,ids| p [label,CohortCurve.counts(ids,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(3).to_a
  runs = inputs.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::FormalCapture.report(data,inputs.map(&:first),inputs.map(&:last))
end
