# frozen_string_literal: true

require_relative "producer_links"

module Chain
  class FormalTransfer < ProducerLinks
    def self.read(root, project)
      load(root, project) do |scan, _, graph, missing, ids, mapping|
        links = scan.links.select { |_, proposal| proposal && proposal.first == :formal && graph.rows.key?(proposal[1]) }
        raise "Identity lost" unless links.compare_by_identity?
        updated = apply(graph, links, [:formal])
        [updated, missing, ids, mapping]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::FormalTransfer.read(*_1) }
  Chain::CohortCurve.measure(runs, pairs.map(&:last))
end
