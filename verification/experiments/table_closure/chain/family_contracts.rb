# frozen_string_literal: true

require_relative "family_limits"

module Chain
  class FamilyContracts < FamilyLimits
    def self.groups(root,project,ids)
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      dir = File.join(project,".sigfactory")
      modules = JSON.parse(File.read(File.join(dir,"cache/lookup-5.json"))).fetch("modules")
      actions = CohortCurve.actions(JSON.parse(File.read(File.join(dir,"facts.json"))).fetch("controllers"),modules)
      families = scan.families(modules) do |kind,entries,common,name|
        owners = entries.map(&:first)
        next unless %i[controller record other_ancestor].include?(kind)
        defined = common.any? do |a|
          eigen = a.start_with?("<") && a.end_with?(">")
          owner = a.delete_prefix("<").delete_suffix(">")
          key = "m:::#{owner}#{eigen ? '.' : '#'}#{name}"
          !owners.include?(key) && modules.dig(owner,eigen ? "own" : "methods",name)
        end
        if defined
          :declared
        elsif kind == :controller && owners.all? { actions.include?(_1) }
          :actions
        else
          :without_declaration
        end
      end
      ids.grep_v(/^m:.*#initialize$/).filter_map do |id|
        kind = families[SignatureFloor.method_key(id)]
        next unless kind
        [id,id.start_with?("p:") ? :"#{kind}_input" : kind]
      end.to_h
    end

    def self.trials(data,groups)
      counts = groups.flat_map(&:values).tally
      p counts
      cases = counts.keys.to_h { |kind| [kind,[kind]] }.merge(overrides: %i[declared declared_input])
      cases.transform_values { |kinds| PaidLimits.measure(OutcomeLimits.grant(data,groups,kinds),nil) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::FamilyContracts.groups(*pair,data[i][1]) }
  Chain::PaidLimits.report(data, Chain::FamilyContracts.trials(data,groups), pairs.map(&:last))
end
