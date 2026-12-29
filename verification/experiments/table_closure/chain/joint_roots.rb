# frozen_string_literal: true

require_relative "gap_partition"

module Chain
  class JointRoots
    def self.classify(inputs,extra,fees,run)
      contracts = inputs & extra
      reviews = inputs & fees
      raise "incomplete" if contracts.empty? || reviews.empty?
      names = contracts.map { |token| JSON.parse(token.delete_prefix("external:")).first.last }.to_set
      matches = reviews.map do |token|
        if token.start_with?("review:memo:")
          field = token.delete_prefix("review:memo:")
          run[1].values.any? { |fields| contracts.include?(fields[field]) } ? :memo : :different
        else
          id,index,step = JSON.parse(token.delete_prefix("review:"))
          name = run[5].fetch(id).fetch(index).last.fetch(step)
          names.include?(name) ? :name : :different
        end
      end
      return :different if matches.all?(:different)
      return :partial if matches.include?(:different)
      matches.all?(:memo) ? :memo : :name
    end

    def self.report(data,runs,projects)
      chosen = nil
      PaidLimits.measure(data,nil) { |keys| chosen = keys }
      groups = Hash.new { |h,k| h[k] = Set.new }
      sizes = Hash.new(0)
      data.each_with_index do |row,i|
        graph,_,extra,fees = row
        paid = chosen.filter_map { |j,key| key if i == j }.to_set
        model = Minimum.new(graph)
        known = model.close(paid)
        GapPartition.partition(row,paid).fetch([:review,:external]).each do |id|
          queue = [id]
          seen = Set[id]
          queue.each do |key|
            model.inputs.fetch(key).each { |dep| queue << dep if !known.include?(dep) && seen.add?(dep) }
          end
          yield i,id,seen,model,known if block_given?
          category = classify(seen,extra,fees,runs[i])
          groups[category] << [i,id]
          sizes[[(seen & extra).size,(seen & fees).size]] += 1
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      p sizes
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::JointRoots.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs,pairs.map(&:last))
end
