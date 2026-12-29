# frozen_string_literal: true

require_relative "unsupplied_uses"
require_relative "protocol_guards"
require_relative "ordinary"

module Chain
  module UnsuppliedProtocol
    def self.names(calls,name)
      calls.filter_map do |call|
        r = call.receiver
        call.name.to_s if Prism::LocalVariableReadNode === r && r.name == name && r.depth.zero?
      end.uniq
    end

    def self.profiles(node,name)
      all = names(ResponseRoute.nodes(node).grep(Prism::CallNode),name)
      prefix = names(EagerLimits.required(node.body),name)
      [all,prefix]
    end

    def self.report(data,roots,projects,tables)
      rows = data.map { {} }
      UnsuppliedUses.report(data,roots,projects,tables) do |i,_,_,node,name,id,usage|
        rows[i][id] = profiles(node,name) if usage == :receiver
      end
      groups = Hash.new { |h,k| h[k] = Set.new }
      rows.each_with_index do |entries,i|
        classes,masks = Ordinary.index(tables[i],entries.values.flatten.to_set)
        entries.each do |id,pair|
          labels = pair.map do |names|
            next :no_use if names.empty?
            mask = names.map { |name| masks[name] }.reduce(:&)
            candidates = classes.each_with_index.filter_map { |name,j| name if mask[j] == 1 }
            ProtocolGuards.common(tables[i],candidates)
          end
          groups[labels] << [i,id]
          groups[:multi] << [i,id] if pair.first.size > 1
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |label,ids| p [label,CohortCurve.counts(ids,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(4).to_a
  runs = inputs.map { |root,project,*| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  tables = inputs.map { |_,_,probe,_| JSON.parse(File.read(File.join(probe,"out/table.json"))).fetch("modules") }
  Chain::UnsuppliedProtocol.report(data,inputs.map(&:first),inputs.map(&:last),tables)
end
