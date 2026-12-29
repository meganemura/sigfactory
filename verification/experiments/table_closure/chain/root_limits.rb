# frozen_string_literal: true

require_relative "memo_sources"

module Chain
  class RootLimits
    def self.category(id, table)
      return :unmapped unless id
      return :known if table.key?(id)
      case id
      when /^external:/ then :contract
      when /^m:/ then :result
      when /^v:/ then :field
      when /^p:/ then :parameter
      else :other
      end
    end

    def self.groups(run)
      _, _, graph, _, _, demands, = run
      table = graph.close
      demands.to_h do |id, requests|
        kinds = requests.map { category(_1.first,table) }.uniq
        keys = requests.each_with_index.flat_map { |request,i| PathPrice.keys(id,i,request,false) }
        [id, [kinds.one? ? kinds.first : :mixed, keys]]
      end
    end

    def self.relax(data, groups, kind)
      data.zip(groups).map do |(graph,ids,extra,fees,missing,stops), rows|
        copy = Graph.new
        copy.rows.merge!(graph.rows)
        removed = Set.new
        rows.each do |id,(group,keys)|
          next unless kind == :all || group == kind
          copy.rows[id] = graph.rows.fetch(id).reject { |edge| keys.include?(edge.source) }
          removed.merge(keys)
        end
        removed.each { copy.rows.delete(_1) }
        [copy,ids,extra,fees - removed,missing,stops]
      end
    end

    def self.trials(data, groups)
      kinds = groups.flat_map { _1.values.map(&:first) }.tally
      p kinds
      [:all, *kinds.keys].to_h { |kind| [kind, PaidLimits.measure(relax(data,groups,kind),nil)] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = runs.map { Chain::RootLimits.groups(_1) }
  Chain::PaidLimits.report(data, Chain::RootLimits.trials(data,groups), pairs.map(&:last))
end
