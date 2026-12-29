# frozen_string_literal: true

require_relative "family_limits"

module Chain
  class FamilyShapes < FamilyLimits
    # Candidate grouping only. Even identical syntax can bind to
    # different owners, constants and lexical environments.
    def self.tree(node)
      return unless node
      tag = case node
            when Prism::CallNode
              [node.name, node.safe_navigation?, node.attribute_write?]
            when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode,
                 Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode,
                 Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::SymbolNode
              node.respond_to?(:name) ? node.name : node.slice
            end
      [node.type,tag,node.compact_child_nodes.map { tree(_1) }]
    end

    def self.outcomes(node)
      returns = ResponseRoute.nodes(node).grep(Prism::ReturnNode)
      (OutcomeLimits.leaves(node.body) + returns).map { tree(_1) }
    end

    def self.groups(root,project,ids)
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      nodes = scan.defs.to_h { |key,defs| [scan.method_id(key),defs.first] }
      matches = {}
      scan.families(modules) do |kind,entries,_,_|
        next if %i[name_only constructor].include?(kind)
        keys = entries.map(&:first)
        [:outcomes,:tree,:text].each do |level|
          keys.group_by do |id|
            node = nodes.fetch(id)
            case level
            when :text then node.slice
            when :tree then tree(node)
            else outcomes(node)
            end
          end.each_value do |subset|
            next unless subset.size >= 2
            subset.each { |id| matches[id] = level }
          end
        end
      end
      ids.grep_v(/^m:.*#initialize$/).filter_map do |id|
        level = matches[SignatureFloor.method_key(id)]
        [id,level] if level
      end.to_h
    end

    def self.trials(data,groups)
      p groups.flat_map(&:values).tally
      { text: [:text], tree: %i[text tree], outcomes: %i[text tree outcomes] }.transform_values do |levels|
        PaidLimits.measure(OutcomeLimits.grant(data,groups,levels),nil)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::FamilyShapes.groups(*pair,data[i][1]) }
  Chain::PaidLimits.report(data, Chain::FamilyShapes.trials(data,groups), pairs.map(&:last))
end
