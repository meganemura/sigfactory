# frozen_string_literal: true

require_relative "binding"

module Chain
  class Unseen < Binding
    # Compare possible destinations in the indexed definitions only.
    # A unique compatible definition is not proof of dispatch.
    def candidates(reference = {})
      table = graph.close
      by_name = Hash.new { |h, k| h[k] = [] }
      targets = {}
      defs.each do |key, nodes|
        message = key.last == "initialize" && !key[1] ? :new : key.last.to_sym
        nodes.each do |node|
          by_name[message] << [key, node.parameters]
          next unless nodes.one?
          node.parameters&.compact_child_nodes&.each do |param|
            next unless param.respond_to?(:name) && param.name
            id = parameter_id(key, param.name)
            group = if @targets.key?(id) && @events[id].empty?
                      :irregular
                    elsif graph.rows.fetch(id, []).any? { _1.stop == :no_visible_call }
                      :ordinary
                    end
            targets[id] = [group, message, key, param.name] if group
          end
        end
      end
      calls = Hash.new { |h, k| h[k] = [] }
      defs.each do |caller, nodes|
        next unless nodes.one?
        @rebound = ResponseRoute.nodes(nodes.first).filter_map { _1.name if _1.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }.to_set
        ResponseRoute.nodes(nodes.first).grep(Prism::CallNode).each do |call|
          next unless by_name.key?(call.name)
          dest = origin(call, caller)
          compatible = by_name[call.name].filter_map do |key, params|
            next unless params
            match = Binding.match(params, call)
            [key, match] if match.is_a?(Hash)
          end
          slot = receiver_slot(call.receiver, caller)
          status, type = reference[slot]
          label = status == :typed && Graph.exact?(type) ? type : nil
          calls[call.name] << [dest, compatible, slot, table[slot]&.type, label, caller, @rebound]
        end
      end
      extra = {}.compare_by_identity
      wide = {}.compare_by_identity
      groups = targets.values.group_by(&:first).transform_values do |group|
        unique = []
        evidence = []
        stages = group.map do |_, message, key, name|
          named = calls[message]
          next :absent if named.empty?
          matches = named.select { |_, pairs| pairs.any? { |k, _| k == key } }
          next :shape if matches.empty?
          dynamic = matches.reject(&:first)
          next :other_owner if dynamic.empty?
          id = parameter_id(key, name)
          edge = graph.rows.fetch(id).find { %i[no_visible_call parameter_shape].include?(_1.stop) }
          possible = wide[edge] = {}
          dynamic.each do |_, pairs, slot, _, _, caller, writes|
            possible[slot] = Set[:receiver] if slot
            kind, value = pairs.find { |k, _| k == key }.last.fetch(name)
            next unless kind == :actual
            @rebound = writes
            possible.merge!(occurrences(value, caller))
          end
          next :ambiguous if dynamic.none? { |_, pairs| pairs.one? }
          next :mixed if dynamic.any? { |_, pairs| !pairs.one? }
          extra[edge] = possible
          unique << [message, by_name.fetch(message).size, dynamic.size]
          evidence << dynamic.map do |_, _, slot, derived, label|
            next :no_slot unless slot
            next :untyped unless derived || label
            next :singleton if key[1]
            next :different unless (derived || label) == key[0]
            derived ? :conditional : :reference
          end.uniq.sort
          kinds = dynamic.map { |_, pairs| pairs.first.last.fetch(name).first }.uniq
          kinds == [:default] ? :default_only : :unique_actual
        end
        { slots: group.size, methods: group.map { _1[2] }.uniq.size, stages: stages.tally, evidence: evidence.tally,
          unique_name: unique.count { |_, count, _| count == 1 },
          one_site: unique.count { |_, _, count| count == 1 } }
      end
      original = @hidden
      begin
        @hidden = original.merge(wide)
        wide_projection = report.fetch(:projection)
        @hidden = original.merge(extra)
        groups.merge(wide: wide_projection, projection: report.fetch(:projection))
      ensure
        @hidden = original
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    scan = Chain::Unseen.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(Prism.parse(Input.read(root)).value)
    scan.build
    p scan.candidates(ENV["REFERENCE"] ? inventory(ENV.fetch("REFERENCE")) : {})
  end
end
