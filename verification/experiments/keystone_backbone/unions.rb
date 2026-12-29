# frozen_string_literal: true

require_relative "components"

module Unions
  module_function

  def solve(graph, start)
    table = graph.rows.keys.to_h { [_1, start] }
    loop do
      changes = 0
      graph.rows.each do |key, edges|
        next if edges.any?(&:stop)
        inputs = edges.map { |e| e.literal ? Set[e.literal] : table.fetch(e.source) }
        result = inputs.reduce(:|)
        next if table[key] == result
        table[key] = result
        changes += 1
      end
      return table if changes.zero?
    end
  end

  def classify(graph, domain)
    lower = solve(graph, Set.new)
    upper = solve(graph, domain)
    forward = Set.new
    loop do
      before = forward.size
      graph.rows.each do |key, edges|
        forward << key if edges.all? { |e| e.literal || forward.include?(e.source) }
      end
      break if before == forward.size
    end
    graph.rows.keys.to_h do |key|
      raise unless lower[key].subset?(upper[key])
      label = if lower[key] != upper[key]
                raise if forward.include?(key)
                :alternative
              elsif forward.include?(key)
                :forward
              else
                :extra
              end
      [key, [label, lower[key]]]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each do |root|
    scanner = Chain::Source.new.initialize_mode(%i[branch short_circuit])
    scanner.scan(Prism.parse(Input.read(root)).value)
    graph = Components.equations(scanner.build)
    prior = Components.classify(graph)
    domain = graph.rows.values.flatten.filter_map(&:literal).to_set
    baseline = Unions.classify(graph, domain)
    wider = Unions.classify(graph, domain | ["::Other"])
    baseline.each do |key, (label, types)|
      counts[label] += 1
      counts[:multi] += 1 if label == :forward && types.size > 1
      counts[[:prior_extra, label]] += 1 if prior[key].first == :extra
      counts[[:wide, wider[key].first]] += 1
      counts[:retained] += 1 if label == :extra && wider[key] == [label, types]
    end
  end
  p counts
end
