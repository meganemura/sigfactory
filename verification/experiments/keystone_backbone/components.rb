# frozen_string_literal: true

require_relative "../table_closure/chain/source"
require_relative "../table_closure/input"

# Exact monomorphic labels. An opaque row contributes no equation.
module Components
  module_function

  def equations(graph, split: false)
    result = Chain::Graph.new
    graph.rows.each do |key, edges|
      if edges.any? { _1.stop || _1.message } || (split && edges.size > 1)
        result.add(key, :return, stop: :opaque)
        next
      end
      edges.each do |edge|
        literal = edge.literal
        literal = "bool" if %w[true false].include?(literal)
        result.add(key, edge.kind, source: edge.source, literal: literal, requires: edge.requires)
      end
    end
    result
  end

  # Agreement implies the output. Disagreement imposes no restriction.
  # Two simultaneous assignments witness variation at every unclosed slot.
  def implication(graph)
    known = graph.close.transform_values(&:type)
    fresh = %w[::BackboneA ::BackboneB]
    raise unless (graph.rows.values.flatten.filter_map(&:literal) & fresh).empty?
    fresh.each do |type|
      model = graph.rows.keys.to_h { |id| [id, known.fetch(id, type)] }
      graph.rows.each do |id, edges|
        next if edges.any?(&:stop)
        inputs = edges.map { |e| e.literal || model.fetch(e.source) }.uniq
        raise if inputs.one? && inputs.first != model.fetch(id)
      end
    end
    known
  end

  def classify(graph, extra: [])
    forward = graph.close
    neighbors = graph.rows.keys.to_h { [_1, Set.new] }
    graph.rows.each do |key, edges|
      edges.filter_map(&:source).each do |source|
        neighbors.fetch(source) << key
        neighbors.fetch(key) << source
      end
    end
    domain = (graph.rows.values.flatten.filter_map(&:literal) + %w[::String ::Integer] + extra).uniq
    labels = {}
    graph.rows.each_key do |root|
      next if labels.key?(root)
      seen = Set[root]
      queue = [root]
      queue.each { |key| neighbors.fetch(key).each { |id| queue << id if seen.add?(id) } }
      constants = queue.flat_map { |key| graph.rows.fetch(key).filter_map(&:literal) }.uniq
      models = domain.select { |type| constants.all? { _1 == type } }
      queue.each do |key|
        labels[key] = if models.empty?
                        [:conflict]
                      elsif forward.key?(key)
                        raise unless models == [forward.fetch(key).type]
                        [:forward, models.first]
                      elsif models.any? { _1 != models.first }
                        [:alternative]
                      else
                        [:extra, models.first]
                      end
      end
    end
    labels
  end
end

if $PROGRAM_NAME == __FILE__
  raise "Supply four pinned source roots" unless ARGV.size == 4
  totals = Hash.new(0)
  ARGV.each do |root|
    scanner = Chain::Source.new.initialize_mode(%i[branch short_circuit])
    scanner.scan(Prism.parse(Input.read(root)).value)
    graph = scanner.build
    basic = Chain::Source.new
    basic.scan(Prism.parse(Input.read(root)).value)
    strict = Components.classify(Components.equations(basic.build))
    equations = Components.equations(graph)
    known = Components.implication(equations)
    totals[:horn_forward] += known.size
    totals[:horn_alternative] += graph.rows.size - known.size
    labels = Components.classify(equations)

    wide = Components.classify(equations, extra: %w[::Other nil])
    split = Components.classify(Components.equations(graph, split: true))
    labels.each do |id, answer|
      totals[answer.first] += 1
      raise unless wide.fetch(id) == answer
      next unless answer.first == :extra
      totals[[:split, split.fetch(id).first]] += 1
      totals[[:type, answer.last]] += 1
      totals[[:position, id[0]]] += 1
      totals[[:without_branches, strict[id] == answer ? :same : :lost]] += 1
      raise if known.key?(id)
    end
  end
  p totals
end
