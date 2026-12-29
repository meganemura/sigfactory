# frozen_string_literal: true

require_relative "override_limits"

module Chain
  class SuperLimits < OverrideLimits
    def super_forms(node)
      return [] unless node
      case node
      when Prism::ForwardingSuperNode then [:implicit]
      when Prism::SuperNode then [node.arguments ? :explicit : :empty]
      else node.compact_child_nodes.flat_map { super_forms(_1) }
      end
    end

    def classify(modules)
      kinds = super
      defs.filter_map do |key,nodes|
        id = method_id(key)
        next unless kinds[id]
        sends = super_forms(nodes.first.body).uniq
        [id,sends.empty? ? :absent : sends.length == 1 ? sends.first : :mixed]
      end.to_h
    end

    def self.groups(root,project,ids)
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      kinds = scan.classify(modules)
      ids.grep_v(/^m:.*#initialize$/).filter_map do |id|
        kind = kinds[SignatureFloor.method_key(id)]
        next unless kind
        next if kind == :absent
        kind = if id.start_with?("m:")
                 :result
               elsif SignatureFloor.method_key(id).end_with?("#initialize")
                 :constructor
               else
                 :parameter
               end
        [id,kind]
      end.to_h
    end

    def self.trials(data,groups)
      counts = groups.flat_map(&:values).tally
      p counts
      cases = counts.keys.to_h { |kind| [kind,[kind]] }.merge(all_sends: counts.keys)
      cases.transform_values { |kinds| PaidLimits.measure(OutcomeLimits.grant(data,groups,kinds),nil) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::SuperLimits.groups(*pair,data[i][1]) }
  Chain::PaidLimits.report(data, Chain::SuperLimits.trials(data,groups), pairs.map(&:last))
end
