# frozen_string_literal: true

require_relative "anchor_components"

module Chain
  module ProjectionBridges
    def self.measure(graph,targets,singletons,known)
      links = Hash.new { |h,k| h[k] = Set.new }
      anchors = Set.new
      graph.rows.each do |id,edges|
        edges.each do |edge|
          anchors << id if edge.literal && Graph.exact?(edge.literal)
          next unless edge.source && !edge.message && !edge.requires.include?(:free_result) && edge.kind != :gate
          links[id] << edge.source
          links[edge.source] << id
        end
      end
      singletons.map do |id|
        hidden = links[id] - targets
        next :no_hidden if hidden.empty?
        seen = Set[id] | hidden
        queue = hidden.to_a
        peers = Set.new
        queue.each do |key|
          links[key].each do |dep|
            next unless seen.add?(dep)
            targets.include?(dep) ? peers << dep : queue << dep
          end
        end
        next :anchor if seen.intersect?(anchors | known)
        peers.empty? ? :dead_end : :peer
      end.tally
    end

    def self.report(data,runs)
      total = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if app == i }
          known = Minimum.new(row.first).close(paid)
          singles = AnchorComponents.unanchored(row,known).select(&:one?).flatten
          raw = ReceiverCeiling.relax(runs[i][2],runs[i][5])
          targets = row[1].grep_v(/^m:.*#initialize$/).to_set | row[2]
          measure(raw,targets,singles,known).each { |key,n| total[key] += n }
        end
      end
      p total
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::ProjectionBridges.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs)
end
