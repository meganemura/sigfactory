# frozen_string_literal: true

require_relative "field_gate"
require_relative "binding"

module Chain
  class FieldRoutes < FieldGate
    def match_field(node, arg)
      dest = origin(node, @key)
      return [:receiver, nil] unless dest
      return [:outside, nil] unless defs.key?(dest)
      return [:ambiguous, nil] unless defs.fetch(dest).one?
      params = defs.fetch(dest).first.parameters
      return [:no_parameters, nil] unless params
      result = Binding.match(params, node)
      return [result, nil] if result.is_a?(Symbol)
      match = result.find { |_, (kind, value)| kind == :actual && value.equal?(arg) }
      return [:unmapped, nil] unless match
      [:matched, parameter_id(dest, match.first)]
    end

    def record(node, arg, kind)
      reason, id = match_field(node, arg)
      source = field(@key, arg.name)
      prior = id && graph.rows.fetch(id, []).any? { _1.source == source }
      @routes << [kind, reason, prior, id, source, node.name]
    end

    def walk(node, state)
      if node.is_a?(Prism::CallNode)
        node.arguments&.arguments&.each do |arg|
          if arg.is_a?(Prism::InstanceVariableReadNode)
            record(node, arg, :positional)
          elsif arg.is_a?(Prism::KeywordHashNode)
            arg.elements.each do |pair|
              next unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode)
              record(node, pair.value, :keyword) if pair.value.is_a?(Prism::InstanceVariableReadNode)
            end
          end
        end
      end
      super
    end

    def compare
      expanded = Chain::Binding.new.initialize_mode([:branch, :short_circuit] + Combination::RULES)
      expanded.defs.merge!(defs)
      expanded.build
      bound = expanded.bound_graph
      base = bound.close
      counts = Hash.new(0)
      needed = Set.new
      stops = Hash.new(0)
      report do |routes|
        added = routes.select { _1[1] == :matched && !_1[2] }
        added.group_by { _1[3] }.each do |id, rows|
          inputs = bound.rows.fetch(id, [])
          fields = rows.map { _1[4] }.uniq
          counts[:targets] += 1
          counts[:included] += rows.count { |r| inputs.any? { _1.source == r[4] } }
          if base.key?(id)
            counts[:answered] += 1
          elsif inputs.empty? || inputs.any?(&:stop)
            counts[:barrier] += 1
          elsif inputs.all? { |edge| fields.include?(edge.source) }
            counts[:field_only] += 1
            needed.merge(inputs.map(&:source) - base.keys)
            counts[:single_field] += 1 if fields.one?
          else
            counts[:mixed] += 1
          end
        end
      end
      needed.each do |field|
        bound.barriers(field, base).each { stops[_1] += 1 }
      end
      counts.merge(needed: needed.size, stops: stops)
    end

    def report
      build
      @routes = []
      collect
      yield @routes if block_given?
      @routes.group_by(&:first).transform_values do |rows|
        added = rows.select { _1[1] == :matched && !_1[2] }
        { total: rows.size, reasons: rows.map { _1[1] }.tally, added: added.size,
          targets: added.map { _1[3] }.uniq.size, fields: added.map { _1[4] }.uniq.size }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::FieldRoutes.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  p ARGV.include?("--compare") ? scan.compare : scan.report
end
