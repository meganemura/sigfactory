# frozen_string_literal: true

require_relative "stop_ancestry"

module Chain
  module PairedEvidence
    def self.classify(origins,fees,extra,demands)
      tokens = origins.map(&:first).to_set
      reviews = tokens & fees
      contracts = tokens & extra
      raise "Missing side" if reviews.empty? || contracts.empty?
      return :memo if reviews.any? { |fee| fee.start_with?("review:memo:") }
      paths = reviews.map do |fee|
        id,index,step = JSON.parse(fee.delete_prefix("review:"))
        request = demands.fetch(id).fetch(index)
        [request.first,step,request.last.size]
      end
      overlap = paths.map(&:first).to_set & contracts
      return :indirect if overlap.empty?
      return :partial unless overlap == contracts && paths.all? { |root,_,_| contracts.include?(root) }
      return :chain if paths.any? { |_,step,size| step > 0 || size > 1 }
      reviews.one? && contracts.one? ? :pair : :multiple
    end

    def self.report(data,runs)
      counts = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if app == i }.to_set
          model = Minimum.new(row.first)
          roots = StopAncestry.roots(row.first,model.inputs.keys.to_set - model.close(paid))
          GapPartition.partition(row,paid).fetch(%i[review external]).each do |id|
            kind = classify(roots.fetch(id),row[3],row[2],runs[i][5])
            counts[kind] += 1
          end
        end
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::PairedEvidence.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs)
end
