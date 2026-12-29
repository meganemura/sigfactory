# frozen_string_literal: true

require_relative "arguments"
require_relative "dispatch"
require_relative "short_circuit"
require_relative "../table_closure/chain/binding"

module Paired
  module_function

  def truthy?(label) = !%w[false nil].include?(label)

  # Keep the fallback domain conditional on taking the right edge.
  def outputs(rows)
    left = rows.map(&:first).uniq
    right = rows.filter_map { |a, b| b unless truthy?(a) }
    left.select { truthy?(_1) } | right
  end

  def local(rows)
    left, right = rows.transpose
    left ||= []
    left.select { truthy?(_1) }.uniq | (left.any? { !truthy?(_1) } ? right : [])
  end

  def source_only(rows)
    result = outputs(rows)
    if rows.any? { |a, b| !truthy?(a) && truthy?(b) }
      result |= rows.map(&:last).select { truthy?(_1) }
    end
    result
  end

  def classify(rows)
    labels = outputs(rows)
    Dispatch.classify(labels, known_receiver: local(rows).size == 1)
  end

  def self.inventory(source, counts)
    scanner = Arguments.new
    scanner.scan(Prism.parse(source).value)
    closed = scanner.build.close
    calls = Hash.new { |h, k| h[k] = [] }
    scanner.defs.each do |owner, methods|
      methods.each do |body|
        ResponseRoute.nodes(body).grep(Prism::CallNode).each { |c| calls[scanner.origin(c, owner)] << [owner, c] }
      end
    end
    scanner.defs.each do |key, bodies|
      next unless bodies.one? && key.last != "initialize"
      nodes = ResponseRoute.nodes(bodies.first)
      ors = nodes.grep(Prism::OrNode)
      next if ors.empty?
      counts[:methods] += 1
      counts[:ors] += ors.size
      ors.each do |node|
        pair = [node.left, node.right]
        next unless pair.all? { _1.is_a?(Prism::LocalVariableReadNode) && _1.depth.zero? }
        counts[:locals] += 1
        names = pair.map(&:name)
        next unless names.uniq.size == 2
        counts[:distinct] += 1
        params = bodies.first.parameters
        formals = params ? params.compact_child_nodes.filter_map { _1.name if _1.respond_to?(:name) } : []
        counts[[:formals, (formals & names).size]] += 1
        counts[[:calls, calls[key].size]] += 1
        rows = []
        widened = []
        unknown = ShortCircuit::DOMAIN.product(ShortCircuit::DOMAIN)
        calls[key].each do |owner, call|
          bound = params ? Chain::Binding.match(params, call) : :absent
          unless bound.is_a?(Hash)
            counts[[:skip, bound]] += 1
            rows.concat(unknown)
            next
          end
          field_sides = []
          domains = names.map do |name|
            binding = bound[name]
            next ShortCircuit::DOMAIN unless binding
            mode, expr = binding
            origin = mode == :default ? key : owner
            literal = Arguments::LITERALS[expr.type]
            next [literal] if literal
            if expr.is_a?(Prism::SelfNode)
              counts[:self] += 1
              next ShortCircuit::DOMAIN - ShortCircuit::FALSEY
            end
            if expr.is_a?(Prism::InstanceVariableReadNode) && !origin[1]
              if block_given?
                field_sides << names.index(name)
                next yield(scanner, origin, expr, names.index(name), closed)
              end
              label = closed[scanner.field(origin, expr.name)]&.type
              counts[label ? :closed_field : :free_field] += 1
              next label == "bool" ? %w[true false] : [label] if label
            end
            ShortCircuit::DOMAIN
          end
          counts[:paired_nil] += 1 if domains.include?(["nil"])
          field_sides.each do |side|
            changed = domains.dup
            changed[side] = ["nil"]
            widened << changed.first.product(changed.last)
          end
          rows.concat(domains.first.product(domains.last))
        end
        writes = nodes.select { _1.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }
        counts[[:written, (writes.map(&:name) & names).size]] += 1
        rows = unknown if rows.empty? || !(writes.map(&:name) & names).empty?
        if block_given? && !outputs(rows).include?("nil")
          counts[:nil_restored] += widened.count { |extra| outputs(rows + extra).include?("nil") }
        end
        counts[[:nil_result, outputs(rows).include?("nil")]] += 1
        counts[[:false_result, outputs(rows).include?("false")]] += 1
        counts[[:base, classify(rows).first]] += 1
        counts[[:wide, classify(rows | unknown).first]] += 1
        counts[:narrows] += 1 if (local(rows) - outputs(rows)).any?
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| Paired.inventory(Input.read(root), counts) }
  p counts
end
