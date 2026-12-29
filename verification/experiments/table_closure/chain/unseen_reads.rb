# frozen_string_literal: true

require_relative "unseen_consumers"
require_relative "outcome_limits"

module Chain
  class UnseenReads < OutcomeLimits
    def self.use(node,name)
      parts = ResponseRoute.nodes(node)
      reads = parts.grep(Prism::LocalVariableReadNode).select { _1.name == name }
      return :no_read if reads.empty?
      exits = leaves(node.body)
      parts.grep(Prism::ReturnNode).each do |ret|
        args = ret.arguments&.arguments || []
        exits.concat(leaves(args.first)) if args.one?
      end
      return :direct if (reads & exits).any?
      return :receiver if exits.grep(Prism::CallNode).any? do |call|
        call.receiver && (ResponseRoute.nodes(call.receiver) & reads).any?
      end
      return :inside if exits.compact.any? { |leaf| (ResponseRoute.nodes(leaf) & reads).any? }
      :elsewhere
    end

    def self.groups(root,entries,row)
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      wanted = entries.select { |_,(kind,_)| kind == :unused }
      inputs = {}
      targets = Hash.new { |h,k| h[k] = Set.new }
      scan.defs.each do |key,nodes|
        next unless nodes.one? && nodes.first.parameters
        nodes.first.parameters.compact_child_nodes.each do |param|
          next unless param.respond_to?(:name) && param.name
          id = scan.parameter_id(key,param.name)
          next unless wanted.key?(id)
          kind = use(nodes.first,param.name)
          inputs[id] = kind
          result = scan.method_id(key)
          next if %i[no_read elsewhere].include?(kind) || key.last == "initialize"
          next unless row[1].include?(result) && row.first.rows.fetch(result,[]).any?(&:stop)
          targets[result] << id
        end
      end
      [inputs,targets,wanted.size]
    end

    def self.trials(data,groups)
      p groups.flat_map { _1.first.values }.tally
      p [groups.sum(&:last),groups.sum { _1[1].size }]
      linked = data.zip(groups).map do |(g,*rest),(_,targets,_)|
        copy = Graph.new
        copy.rows.merge!(g.rows)
        targets.each do |id,inputs|
          copy.rows[id] = g.rows.fetch(id).reject(&:stop)
          inputs.each { |source| copy.add(id,:hypothesis,source: source) }
        end
        [copy,*rest]
      end
      grants = groups.map { |_,targets,_| targets.transform_values { :result } }
      { free_results: PaidLimits.measure(grant(data,grants,[:result]),nil),
        linked: PaidLimits.measure(linked,nil) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = Chain::UnseenConsumers.groups(data)
  rows = pairs.map.with_index { |pair,i| Chain::UnseenReads.groups(pair.first,groups[i],data[i]) }
  Chain::PaidLimits.report(data, Chain::UnseenReads.trials(data,rows), pairs.map(&:last))
end
