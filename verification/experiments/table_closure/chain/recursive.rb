# frozen_string_literal: true

require_relative "retain"

module Chain
  class Recursive
    def self.reduce(graph)
      reduced = Graph.new
      graph.rows.each do |id, edges|
        recursive, terminal = edges.partition { _1.source == id }
        eligible = id.start_with?("m:") && !recursive.empty? && !terminal.empty? &&
          recursive.all? { _1.kind == :return && !_1.message && _1.requires.include?(:dispatch) }
        unless eligible
          reduced.rows[id] = edges
          next
        end
        needs = recursive.flat_map(&:requires) | [:strict_subcall, :same_body, :finite_return]
        reduced.rows[id] = terminal.map { |e| e.with(requires: e.requires | needs) }
      end
      reduced
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Exits.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  scan.build
  before = scan.exits
  after = Chain::Recursive.reduce(before)
  reference = inventory(ARGV.last)
  p changed: before.rows.count { |k, es| after.rows[k] != es },
    retained: Chain::Retain.new(scan.graph, after, reference).measure,
    replay: scan.replay(reference, after)
end
