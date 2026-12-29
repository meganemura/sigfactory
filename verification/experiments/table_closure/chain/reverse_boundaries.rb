# frozen_string_literal: true

require_relative "paid_limits"
require_relative "memo_sources"

module Chain
  module ReverseBoundaries
    def self.groups(graph,open,known,joins: false)
      parent = {}
      blocked = Set.new
      open.each do |id|
        gates,values = graph.rows.fetch(id,[]).partition { |e| e.kind == :gate }
        if joins
          values = values.reject { |e| e.literal || known.include?(e.source) }
        end
        next if values.empty? || values.any? { |e| !open.include?(e.source) || e.message || e.requires.include?(:free_result) }
        sources = values.map(&:source).uniq
        next unless sources.one?
        parent[id] = sources.first
        blocked << id unless gates.all? { |e| known.include?(e.source) }
      end
      groups = Hash.new { |h,k| h[k] = {} }
      open.each do |id|
        next unless id.start_with?("m:","p:")
        path = Set.new
        root = id
        root = parent[root] while parent.key?(root) && path.add?(root)
        next if path.empty? || path.include?(root)
        groups[root][id] = !path.intersect?(blocked)
      end
      groups
    end

    def self.report(data,joins: true)
      counts = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |(graph,ids,_,_,missing),i|
          paid = chosen.filter_map { |app,id| id if app == i }
          model = Minimum.new(graph)
          known = model.close(paid)
          open = (ids.to_set & model.inputs.keys) - missing - known
          strict = groups(graph,open,known).values.flat_map(&:keys).to_set
          groups(graph,open,known,joins: joins).each do |root,targets|
            counts[:additional] += (targets.keys - strict.to_a).size
            counts[:roots] += 1
            counts[:followers] += targets.size
            counts[:clear] += targets.values.count(true)
            counts[:shared] += 1 if targets.size > 1
            counts[:mixed] += 1 if (targets.keys + [root]).map { |k| k[0] }.uniq.sort & %w[m p] == %w[m p]
            counts[[:fanout,targets.size]] += 1
          end
        end
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::ReverseBoundaries.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs))
end
