# frozen_string_literal: true

require_relative "arguments"

class Producers < Arguments
  # A finite grounded tree is required. A cycle or missing input
  # keeps a residual alternative even if other inputs are known.
  def origins(id, path = Set.new)
    return Set[nil] if path.include?(id)
    return Set[@closed[id].type] if @closed.key?(id)
    rows = graph.rows.fetch(id, [])
    return Set[nil] if rows.empty?
    rows.each_with_object(Set.new) do |edge, result|
      if edge.source && !edge.message
        result.merge(origins(edge.source, path | [id]))
      else
        result << edge.literal
      end
    end
  end

  def audit(source, counts)
    scan(Prism.parse(source).value)
    build
    measure_graph(counts)
  end

  def measure_graph(counts, cohort = nil)
    @closed = graph.close
    graph.rows.each do |id, edges|
      next if cohort && !cohort.include?(id)
      next unless edges.any?(&:message)
      results = edges.flat_map do |edge|
        next [edge.literal || @closed[edge.source]&.type] unless edge.message
        stops = graph.rows.fetch(edge.source, []).filter_map(&:stop).uniq
        counts[[:direct, stops.one? ? stops.first : :multiple]] += 1 unless stops.empty?
        tags = origins(edge.source)
        counts[[:receiver, tags.include?(nil) ? :partial : :complete, [tags.compact.size, 2].min]] += 1
        tags.map do |tag|
          next unless tag
          key = [tag, false, edge.message]
          projection(key) ? substitute(key, @calls.fetch(edge)) : @closed[method_id(key)]&.type
        end
      end
      label = Dispatch.classify(results, known_receiver: @closed.key?(id))
      counts[[:base, label.first]] += 1
      counts[[:wide, Dispatch.classify(results + [nil]).first]] += 1
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| Producers.new.audit(Input.read(root), counts) }
  p counts
end
