# frozen_string_literal: true

require_relative "source"
require_relative "../input"
require_relative "../transitions"

module Chain
  class Assignment < Source
    attr_reader :sites

    def build
      @sites = []
      super
    end

    def edge(target, kind, key, expr, requires = [])
      if expr.is_a?(Prism::CallNode) && expr.attribute_write? && !expr.safe_navigation? && !expr.block
        args = expr.arguments&.arguments || []
        if !args.empty? && args.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) }
          @sites << [target, expr.name == :[]= ? :index : :writer]
          return edge(target, kind, key, args.last, requires + [:assignment_result])
        end
      end
      super
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  tree = Prism.parse(Input.read(root)).value
  reference = inventory(project)
  before, after = [Chain::Source, Chain::Assignment].map do |klass|
    scan = klass.new.initialize_mode([:branch, :short_circuit])
    scan.scan(tree)
    scan.build
    scan
  end
  base = before.graph.close
  expanded = after.graph.close
  raise "Lost result" unless base.all? { |id, answer| expanded[id] == answer }
  delta = expanded.except(*base.keys)
  matches = delta.map do |id, answer|
    status, type = reference[id]
    next :unchecked unless status == :typed && Chain::Graph.exact?(type)
    next :narrower_boolean if type == "bool" && %w[true false].include?(answer.type)
    answer.type == type ? :agree : :different
  end.tally
  p sites: after.sites.map(&:last).tally, fresh: delta.size, checks: matches,
    downstream: (delta.keys - after.sites.map(&:first)).size,
    stops: after.sites.map(&:first).uniq.flat_map { after.graph.barriers(_1, expanded) }.tally
end
