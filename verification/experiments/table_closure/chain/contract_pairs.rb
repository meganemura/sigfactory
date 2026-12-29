# frozen_string_literal: true

require_relative "family_combinations"

module Chain
  class ContractPairs
    def self.trace(row,demands,id,paid)
      graph,_,extra,fees = row
      seen = Set.new
      queue = [id]
      queue.each do |key|
        next if paid.include?(key) || !seen.add?(key)
        queue.concat(graph.rows.fetch(key).filter_map(&:source))
      end
      contracts = seen & extra
      reviews = seen & fees
      raise "expected joint inputs" if contracts.empty? || reviews.empty?
      pairs = reviews.filter_map do |fee|
        next if fee.start_with?("review:memo:")
        target,index,step = JSON.parse(fee.delete_prefix("review:"))
        request = demands.fetch(target).fetch(index)
        root = request.first
        next unless contracts.include?(root)
        [fee,root,step]
      end
      status = if reviews.any? { _1.start_with?("review:memo:") } then :memo
               elsif pairs.empty? then :separate
               elsif pairs.size != reviews.size || pairs.map { _1[1] }.to_set != contracts then :partial
               elsif reviews.one? && contracts.one? && pairs.first.last.zero? then :single_first
               else :linked end
      [status,contracts,reviews,pairs]
    end

    def self.report(data,runs,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      counts = Hash.new(0)
      sources = Hash.new { |h,k| h[k] = Set.new }
      FamilyCombinations.report(data,projects) do |i,id,sets,paid|
        next unless sets == [%i[reviews contracts]]
        status,contracts,reviews,pairs = trace(data[i],runs[i][5],id,paid)
        groups[status] << [i,id]
        counts[[contracts.size,reviews.size]] += 1
        contracts.each { |key| sources[[i,key]] << [i,id] }
        yield i,id,status,pairs if block_given?
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
      p counts,sources.values.map(&:size).tally
    end
  end
end
