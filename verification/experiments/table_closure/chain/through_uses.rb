# frozen_string_literal: true

require_relative "through_chain"

module Chain
  class ThroughUses < Source
    def self.owner(label)
      status, type = label
      return unless status == :typed && Graph.exact?(type) && type.start_with?("::")
      type.delete_prefix("::")
    end

    def self.consumer(parent)
      return :receiver unless %i[map each select reject].include?(parent.name) &&
                              !parent.arguments && !parent.safe_navigation?
      block = parent.block
      if block.is_a?(Prism::BlockArgumentNode)
        return :symbol if block.expression.is_a?(Prism::SymbolNode)
      elsif block.is_a?(Prism::BlockNode)
        params = block.parameters
        if params.is_a?(Prism::BlockParametersNode) && (args = params.parameters) &&
           args.requireds.one? && args.requireds.first.is_a?(Prism::RequiredParameterNode) &&
           args.compact_child_nodes == args.requireds
          return :parameter
        end
      end
      :receiver
    end

    def uses(links, reference)
      table = build.close
      names = links.keys.map(&:last).to_set
      rows = []
      defs.each do |key, bodies|
        next unless bodies.one?
        method = bodies.first
        @rebound = ResponseRoute.nodes(method).filter_map do |node|
          node.name if node.class.name.match?(/LocalVariable.*(?:Write|Target)Node/)
        end.to_set
        visit = lambda do |node, parent|
          next if %i[class_node module_node singleton_class_node def_node block_node lambda_node].include?(node.type)
          if node.is_a?(Prism::CallNode) && names.include?(node.name.to_s) &&
             !node.arguments && !node.block && !node.safe_navigation?
            recv = node.receiver
            owner = nil
            origin = :unresolved
            if !recv || recv.is_a?(Prism::SelfNode)
              unless key[1]
                owner = key.first.delete_prefix("::")
                origin = :lexical
              end
            elsif (id = receiver_slot(recv, key))
              if table[id]
                owner = table[id].type.delete_prefix("::")
                origin = :graph
              elsif (owner = ThroughUses.owner(reference[id]))
                origin = :signature
              end
            end
            token = [owner, node.name.to_s]
            origin = :different if owner && !links.key?(token)
            role = if parent.is_a?(Prism::CallNode) && parent.receiver == node
                     ThroughUses.consumer(parent)
                   elsif parent.is_a?(Prism::InstanceVariableWriteNode)
                     :field
                   elsif parent.is_a?(Prism::ArgumentsNode)
                     :argument
                   elsif method.body.is_a?(Prism::StatementsNode) && method.body.body.last == node
                     :tail
                   else
                     :other
                   end
            rows << [origin, role, token]
            yield origin, role, token, node, parent, method, key if block_given?
          end
          node.compact_child_nodes.each { visit.call(_1, node) }
        end
        visit.call(method.body, method) if method.body
      end
      matched = rows.select { |_, _, token| links.key?(token) }
      { declarations: links.size, origins: rows.map(&:first).tally, used: matched.map(&:last).uniq.size,
        roles: matched.map { |origin, role, _| [origin, role] }.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    tree = Prism.parse(Input.read(root)).value
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    file = File.join(root, "config/initializers/inflections.rb")
    rules = File.file?(file) ? Chain::ThroughChain.inflections(Prism.parse_file(file).value) : {}
    links = {}
    Chain::ThroughChain.new(tree, modules, rules).summary { |o, k, t| links[[o, k]] = t if t.is_a?(String) }
    scan = Chain::ThroughUses.new.initialize_mode([:branch, :short_circuit])
    scan.scan(tree)
    p scan.uses(links, inventory(project))
  end
end
