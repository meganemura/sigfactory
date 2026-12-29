# frozen_string_literal: true

require_relative "family_contracts"

module Chain
  class OverrideLimits < FamilyContracts
    def self.parent(modules,key)
      owner,eigen,name = key
      scope = owner.delete_prefix("::")
      ancestors = modules.dig(scope,eigen ? "itself" : "objects")
      index = ancestors&.index(eigen ? "<#{scope}>" : scope)
      return unless index
      ancestors.drop(index+1).each do |entry|
        singleton = entry.start_with?("<") && entry.end_with?(">")
        klass = singleton ? entry[1...-1] : entry
        table = modules.dig(klass,singleton ? "own" : "methods")
        return unless table
        next unless table.key?(name)
        info = table.fetch(name)
        return :opaque unless info.is_a?(Array) && info[0].is_a?(String) && info[1].is_a?(Integer) && info[2] == name
        return info.first.include?("/app/") ? :app : :external
      end
      nil
    end

    def classify(modules)
      defs.filter_map do |key,nodes|
        next unless nodes.one?
        kind = self.class.parent(modules,key)
        next unless kind
        node = nodes.first
        body = node.body
        if kind != :opaque && body.is_a?(Prism::StatementsNode) && body.body.one? &&
           body.body.first.is_a?(Prism::ForwardingSuperNode) && !body.body.first.block &&
           self.class.shape(node.parameters) == [0,0,[]]
          kind = :forward
        end
        [method_id(key),kind]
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
        kind = SignatureFloor.method_key(id).end_with?("#initialize") ? :constructor_input : :input if id.start_with?("p:")
        [id,kind]
      end.to_h
    end

    def self.trials(data,groups)
      counts = groups.flat_map(&:values).tally
      p counts
      cases = counts.keys.to_h { |kind| [kind,[kind]] }.merge(all_overrides: counts.keys)
      cases.transform_values { |kinds| PaidLimits.measure(OutcomeLimits.grant(data,groups,kinds),nil) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::OverrideLimits.groups(*pair,data[i][1]) }
  Chain::PaidLimits.report(data, Chain::OverrideLimits.trials(data,groups), pairs.map(&:last))
end
