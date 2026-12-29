# frozen_string_literal: true

require_relative "field_effects"

module Rechecks
  module_function

  # Surviving rows of guard one (x,t), transition (x,y), guard two (y,t).
  def filter(first, transition, second)
    domains = [transition.map(&:first).uniq, transition.map(&:last).uniq, (first + second).map(&:last).uniq]
    loop do
      sizes = domains.map(&:size)
      [[0, 2, first], [0, 1, transition], [1, 2, second]].each do |i, j, rows|
        live = rows.select { |a, b| domains[i].include?(a) && domains[j].include?(b) }
        domains[i] &= live.map(&:first)
        domains[j] &= live.map(&:last)
      end
      return domains.last if domains.map(&:size) == sizes
    end
  end

  def results(first, transition, second)
    first.filter_map do |x, t|
      t if transition.any? { |a, y| x == a && second.include?([y, t]) }
    end.uniq
  end

  def classify(first, transition, second)
    exact = results(first, transition, second)
    local = filter(first, transition, second)
    raise unless (exact - local).empty?
    Dispatch.classify(exact, known_receiver: local.size == 1)
  end

  def inventory(source, counts)
    Paired.inventory(source, counts) do |scanner, owner, read, _side, _closed|
      bodies = scanner.defs.fetch(owner)
      gate = FieldPaths.gate(bodies.first, read) if bodies.one?
      next ShortCircuit::DOMAIN unless gate
      groups = FieldEffects.interval(bodies.first, read, gate.last)
      next ShortCircuit::DOMAIN unless groups
      predicates = groups.fetch(:guard) + groups.fetch(:middle)
      counts[[:checks, predicates.size]] += 1
      reads = predicates.map do |predicate|
        ResponseRoute.nodes(predicate).select { |n| n.is_a?(Prism::InstanceVariableReadNode) && n.name == read.name }
      end
      counts[[:same_field, reads.count { !_1.empty? }]] += 1
      if reads.count { !_1.empty? } > 1
        names_on_field = predicates.flat_map do |predicate|
          ResponseRoute.nodes(predicate).grep(Prism::CallNode).select { |c| c.receiver.is_a?(Prism::InstanceVariableReadNode) && c.receiver.name == read.name }.map(&:name)
        end
        counts[[:messages, names_on_field.size, names_on_field.uniq.size]] += 1
        counts[:other_checks] += 1 if reads[1].empty?
        tail = predicates.last
        parents = {}
        ResponseRoute.nodes(tail).each { |node| node.compact_child_nodes.each { |child| parents[child] = node } }
        reads.last.each { |r| counts[[:use, parents[r]&.type]] += 1 }
        counts[:second_visible] += 1 if tail.is_a?(Prism::CallNode) && scanner.defs.keys.any? { |k| !k[1] && k.last == tail.name.to_s }
        counts[:simple] += 1 if predicates.drop(1).any? { |n| n.is_a?(Prism::CallNode) && n.receiver.is_a?(Prism::InstanceVariableReadNode) && n.receiver.name == read.name }
      end
      names = predicates.map do |predicate|
        ResponseRoute.nodes(predicate).grep(Prism::LocalVariableReadNode).map(&:name).uniq
      end
      counts[:common_local] += 1 if names.flatten.tally.values.any? { _1 >= 2 }
      counts[:same_test] += 1 if predicates.map(&:slice).uniq.size < predicates.size
      ShortCircuit::DOMAIN
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| Rechecks.inventory(Input.read(root), counts) }
  p counts
end
