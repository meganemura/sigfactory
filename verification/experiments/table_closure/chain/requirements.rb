# frozen_string_literal: true

require_relative "isolated"

module Chain
  class Requirements < Isolated
    SCOPES = [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode,
              Prism::BlockNode, Prism::LambdaNode].freeze
    REFLECTION = %i[binding eval local_variable_set instance_eval class_eval module_eval].freeze

    def signature(node, parent)
      return :other unless parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node)
      return :safe if parent.safe_navigation?
      return :complex if parent.block || parent.attribute_write?
      args = parent.arguments&.arguments || []
      return :complex if args.any? { |arg| [Prism::SplatNode, Prism::KeywordHashNode,
                                           Prism::ForwardingArgumentsNode].any? { arg.is_a?(_1) } }
      [parent.name, args.size]
    end

    def profiles
      slots = isolated
      rows = {}
      defs.each do |key, bodies|
        next unless bodies.one?
        body = bodies.first
        nodes = ResponseRoute.nodes(body)
        reads = nodes.grep(Prism::LocalVariableReadNode).select { _1.depth.zero? }.group_by(&:name)
        next if reads.empty?
        written = nodes.filter_map { _1.name if _1.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }.to_set
        dynamic = nodes.grep(Prism::CallNode).any? { REFLECTION.include?(_1.name) }
        seen = Hash.new { |h, k| h[k] = [] }
        walk = lambda do |node, parent|
          next if SCOPES.any? { node.is_a?(_1) }
          if node.is_a?(Prism::LocalVariableReadNode) && node.depth.zero?
            seen[node.name] << signature(node, parent)
          end
          node.compact_child_nodes.each { walk.call(_1, node) }
        end
        walk.call(body.body, nil) if body.body
        body.parameters&.compact_child_nodes&.each do |param|
          next unless param.respond_to?(:name) && param.name && reads.key?(param.name)
          id = parameter_id(key, param.name)
          next unless slots.include?(id)
          uses = seen.fetch(param.name, [])
          calls = uses.grep(Array).uniq.sort
          category = if written.include?(param.name)
                       :assigned
                     elsif dynamic
                       :reflection
                     elsif uses.empty?
                       :scope_or_default
                     elsif calls.empty?
                       :no_simple_send
                     elsif uses.all? { _1.is_a?(Array) }
                       :only_send
                     else
                       :mixed
                     end
          rows[id] = [category, uses, calls]
        end
      end
      rows
    end

    def self.report(rows)
      stable = rows.select { |status, _, _| [:only_send, :mixed, :no_simple_send].include?(status) }
      profiles = stable.map(&:last).reject(&:empty?)
      counts = profiles.tally
      { status: rows.map(&:first).tally, uses: stable.flat_map { _1[1] }.map { _1.is_a?(Array) ? :send : _1 }.tally,
        with_calls: profiles.size, distinct: counts.size, shared: counts.values.count { _1 > 1 },
        shared_slots: counts.values.select { _1 > 1 }.sum, largest: counts.values.max,
        obligations: profiles.sum(&:size), unique_calls: profiles.flatten(1).uniq.size }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  combined = []
  ARGV.each do |root|
    scan = Chain::Requirements.new.initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(Input.read(root)).value)
    scan.build
    rows = scan.profiles.values
    p Chain::Requirements.report(rows)
    combined.concat(rows)
  end
  p combined: Chain::Requirements.report(combined)
end
