# frozen_string_literal: true

require_relative "anchor_components"
require_relative "assignment_overlap"

module Chain
  module SingletonOverlap
    def self.report(data,pairs)
      counts = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if app == i }.to_set
          known = Minimum.new(row.first).close(paid)
          singles = AnchorComponents.unanchored(row,known).select(&:one?).flatten.to_set
          scan = AssignmentOverlap.new
          scan.scan(Prism.parse(Input.read(pairs[i].first)).value)
          ids = row[1].grep_v(/^m:.*#initialize$/).to_set - row[4]
          groups = scan.overlaps(ids)
          isolated = Set.new
          singles.each do |id|
            peers = groups.select { |set| set.include?(id) }.reduce(Set.new,:|) - [id]
            next if peers.empty?
            state = if peers.intersect?(known - paid) then :derived
                    elsif peers.intersect?(paid) then :paid
                    elsif peers.intersect?(singles) then :isolated
                    else :other
                    end
            counts[[id[0],state]] += 1
            isolated << id if state == :isolated
          end
          yield scan,isolated,row if block_given?
        end
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::SingletonOverlap.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs)
end
