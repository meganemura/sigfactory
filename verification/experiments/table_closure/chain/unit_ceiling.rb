# frozen_string_literal: true

require_relative "signature_floor"

module Chain
  class UnitCeiling
    def self.unit(id,kind,modules,owners)
      return id if kind == :slot || id.start_with?("v:")
      signature = SignatureFloor.method_key(id)
      return signature if kind == :signature
      owner,mode,name = signature.delete_prefix("m:::").partition(/[.#]/)
      return owner if kind == :owner
      ancestors = modules.dig(owner,"objects") || []
      ancestor = ancestors.reverse.find { |entry| owners.include?([entry,mode,name]) }
      [ancestor || owner,mode,name]
    end

    # Minimum cost to cover at least n reviewed targets. Each distinct
    # fee set must be disjoint from all other sets.
    def self.costs(groups)
      seen = Set.new
      dp = [0]
      groups.each do |checks,width|
        raise "Overlapping checks" unless (seen & checks).empty?
        seen.merge(checks)
        (dp.size-1).downto(0) do |n|
          next unless dp[n]
          dp[n+width] = [dp[n+width] || Float::INFINITY,dp[n]+checks.size].min
        end
      end
      (dp.size-2).downto(0) { |n| dp[n] = [dp[n] || Float::INFINITY,dp[n+1]].min }
      dp
    end

    def self.curve(widths,costs,free,offset)
      best = 0
      minimum = Float::INFINITY
      prefix = 0
      [0,*widths.sort.reverse].each_with_index do |w,i|
        prefix += w
        remaining = 393-offset-i
        if remaining >= 0
          n = (costs.bsearch_index { |c| c > remaining } || costs.size)-1
          best = [best,free+prefix+n].max
        end
        need = [3541-free-prefix,0].max
        minimum = [minimum,offset+i+costs[need]].min if need < costs.size
      end
      [best,minimum]
    end

    def self.report(data,projects)
      widths = %i[slot signature lineage owner].to_h { |k| [k,[]] }
      reviews = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |(g,ids,extra,fees,missing,_),i|
          paid = chosen.filter_map { |j,key| key if j == i }.to_set
          model = Minimum.new(g)
          targets = ids.grep_v(/^m:.*#initialize$/).to_set
          stops = (targets - missing - model.close(paid | extra | fees)) & model.forced
          modules = JSON.parse(File.read(File.join(projects[i],".sigfactory/cache/lookup-5.json"))).fetch("modules")
          owners = stops.filter_map { |id| SignatureFloor.method_key(id)&.delete_prefix("m:::")&.partition(/[.#]/) }.to_set
          widths.each { |kind,list| list.concat(stops.map { |id| unit(id,kind,modules,owners) }.tally.values) }
          (targets - stops).each do |id|
            checks = g.rows.fetch(id,[]).filter_map { |e| [i,e.source] if fees.include?(e.source) }.to_set
            reviews[checks] += 1 unless checks.empty?
          end
        end
      end
      costs = self.costs(reviews)
      p reviews: reviews.values.sum
      widths.each do |kind,list|
        free = 3934-list.sum
        p kind: kind, groups: list.size, direct: list.max(393).sum,
          current: curve(list,costs,free-reviews.values.sum,0), hypothetical: curve(list,[0],free,4)
      end
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::UnitCeiling.report(data,pairs.map(&:last))
end
