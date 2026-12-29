# frozen_string_literal: true

require_relative "family_shapes"

module Chain
  class FamilyEvidence < FamilyShapes
    def self.groups(root,project,row)
      graph,ids,_,fees,_,_ = row
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      nodes = scan.defs.to_h { |key,defs| [scan.method_id(key),defs.first] }
      matches = {}
      scan.families(modules) do |kind,entries,_,_|
        next if %i[name_only constructor].include?(kind)
        keys = entries.map(&:first).select { ids.include?(_1) && graph.rows.key?(_1) }
        keys.group_by { |id| nodes.fetch(id).slice }.each_value do |subset|
          next unless subset.size >= 2
          subset.group_by do |id|
            graph.rows.fetch(id).map do |edge|
              source = fees.include?(edge.source) ? :review : edge.source
              [edge.kind,source,edge.literal,edge.stop,edge.requires,edge.message]
            end
          end.each_value do |set|
            kind = if set.one?
                     :different
                   elsif graph.rows.fetch(set.first).any? { _1.stop || fees.include?(_1.source) }
                     :unresolved
                   else
                     :same_inputs
                   end
            set.each { |id| matches[id] = kind }
          end
        end
      end
      matches
    end

    def self.trials(data,groups)
      counts = groups.flat_map(&:values).tally
      p counts
      counts.keys.to_h do |kind|
        [kind,PaidLimits.measure(OutcomeLimits.grant(data,groups,[kind]),nil)]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::FamilyEvidence.groups(*pair,data[i]) }
  Chain::PaidLimits.report(data, Chain::FamilyEvidence.trials(data,groups), pairs.map(&:last))
end
