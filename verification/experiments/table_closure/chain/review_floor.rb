# frozen_string_literal: true

require_relative "memo_sources"

module Chain
  class ReviewFloor
    # Discard every value dependency, including receiver roots, but keep
    # existing review tokens. Every additional bucket costs one decision.
    def self.buckets(g,ids,fees)
      ids.grep_v(/^m:.*#initialize$/).to_h do |id|
        edges = g.rows.fetch(id)
        checks = edges.filter_map { |e| e.source if fees.include?(e.source) }.uniq
        stops = edges.filter_map(&:stop)
        label = if checks.any?
                  :priced
                elsif stops.intersect?(%i[no_visible_call parameter_shape argument_shape]) && id.start_with?("p:")
                  :incoming
                elsif stops.intersect?(%i[complex_call external_call receiver external_constructor])
                  :send
                else
                  :free
                end
        [id,[label,checks]]
      end
    end

    def self.bound(data, required)
      sizes = Hash.new(0)
      free = 0
      data.each_with_index do |rows,i|
        rows.each do |id,(label,fees)|
          unless required.include?(label)
            free += 1
            next
          end
          token = case label
                  when :priced then fees.first
                  when :incoming then id.split("(",2).first
                  when :send then id
                  end
          sizes[[i,label,token]] += 1
        end
      end
      total = data.sum(&:size)
      budget = total / 10
      ordered = sizes.values.sort.reverse
      upper = free + ordered.take(budget).sum
      { free: free, groups: sizes.size, covered: upper, deficit: [total-budget-upper,0].max }
    end

    # Identical sets may be shared. Otherwise the current fee sets
    # must be disjoint. Keep all results of one check together.
    def self.paths(data)
      costs = Hash.new(0)
      free = 0
      data.each_with_index do |rows,i|
        rows.each_value do |_,fees|
          if fees.empty?
            free += 1
          else
            costs[[i,fees.sort]] += 1
          end
        end
      end
      tokens = costs.keys.flat_map { |i,fees| fees.map { |key| [i,key] } }
      raise "Overlapping paths" unless tokens.uniq.size == tokens.size
      total = data.sum(&:size)
      budget = total / 10
      dp = Array.new(tokens.size + 1, free)
      costs.each do |(_,fees),count|
        dp.size.pred.downto(fees.size) do |k|
          dp[k] = [dp[k], dp[k-fees.size]+count].max
        end
      end
      target = total - budget
      upper = dp.fetch(budget,dp.last)
      { free: free, tokens: tokens.size, sizes: costs.keys.map { _1.last.size }.tally,
        covered: upper, deficit: [target-upper,0].max, minimum: dp.index { _1 >= target } }
    end

    def self.report(data)
      groups = data.map { |g,ids,_,fees,*| buckets(g,ids,fees) }
      p groups.flat_map { _1.values.map(&:first) }.tally
      p paths(groups)
      [[:priced], [:priced,:incoming], [:priced,:send], [:incoming,:send], [:priced,:incoming,:send]].each do |required|
        p required: required, bound: bound(groups,required)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  Chain::ReviewFloor.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs))
end
