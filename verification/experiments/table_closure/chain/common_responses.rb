# frozen_string_literal: true

require_relative "external_tails"

module Chain
  class CommonResponses < ExternalTails
    def wrapper?(key)
      owner = JSON.parse(key.delete_prefix("external:")).first
      return false unless owner.take(2) == ["::ActionController::Instrumentation",false]
      info = @modules.dig(owner.first.delete_prefix("::"),"methods",owner.last)
      node = info && body(owner,info)
      node && ResponseRoute.nodes(node).any? { |n| %i[super_node forwarding_super_node].include?(n.type) }
    end

    def self.report(data,pairs,projects)
      base,followers = PaidLimits.measure(data,nil)
      known = base | followers
      any = Set.new
      only = Set.new
      data.each_with_index do |row,i|
        reader = new(*pairs[i])
        group = reader.groups(row).select { |id,_| known.include?([i,id]) }
        keys = group.values.flat_map(&:last).tally.select { |_,n| n >= 40 }.keys.to_set
        raise "Different wrapper" unless keys.all? { |key| reader.wrapper?(key) }
        group.each do |id,(_,sources)|
          any << [i,id] if sources.any? { |key| keys.include?(key) }
          only << [i,id] if sources.all? { |key| keys.include?(key) }
        end
      end
      ids = data.flat_map.with_index { |row,i| row[1].grep_v(/^m:.*#initialize$/).map { |id| [i,id] } }.to_set
      masks = CohortCurve.masks(ids,projects)
      p any: CohortCurve.counts(any,masks), only: CohortCurve.counts(only,masks)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::CommonResponses.report(data,pairs,pairs.map(&:last))
end
