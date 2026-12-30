# frozen_string_literal: true

require_relative "covered_writers"

module Chain
  # After a successful write, follow only operations that cannot call
  # application code or replace the pending return. A field read is not
  # an alias: another writer can intervene. Only local copies are stable.
  class ReturnedStores < CoveredWriters
    def collect(id)
      terms = super
      throw :stop,:unchanged unless @needs.include?(:returned_store)
      terms
    end

    def resolve_store(node,key,host)
      packet = packets.fetch(key)
      site = packet.sites.fetch([node.type,node.location.start_offset]).first
      if key.last!="initialize" && terminal_source?(key) &&
          %i[instance_variable_write_node instance_variable_or_write_node
             instance_variable_and_write_node instance_variable_operator_write_node].include?(site.type) &&
          preserved?(packet.body,site)
        events[@current] << :returned_store
        @needs.merge(%i[writer_packet host_writer returned_store])
        return product(method_id(key))
      end
      super
    end

    def local?(node)
      Prism::LocalVariableReadNode===node && node.depth.zero?
    end

    def preserved?(body,site)
      parents = {}.compare_by_identity
      ResponseRoute.nodes(body).each do |n|
        n.compact_child_nodes.each { |child| parents[child] = n }
      end
      # A captured local can change independently of this suffix.
      return false if parents.keys.any? { |n| n.respond_to?(:depth) && n.depth.positive? &&
        n.type.to_s.start_with?("local_variable") }
      aliases = Set.new
      if !(Prism::InstanceVariableOperatorWriteNode===site) && local?(site.value)
        aliases << site.value.name
      end
      current = site
      while (parent = parents[current])
        case parent
        when Prism::DefNode
          return parent.equal?(body) && current.equal?(body.body)
        when Prism::StatementsNode
          index = parent.body.index { |n| n.equal?(current) }
          parent.body.drop(index+1).each do |n|
            case n
            when Prism::LocalVariableWriteNode
              return false unless n.depth.zero? && local?(n.value) && aliases.include?(n.value.name)
              aliases << n.name
            when Prism::LocalVariableReadNode
              return false unless local?(n) && aliases.include?(n.name)
            when Prism::ReturnNode
              args = n.arguments&.arguments
              return false unless args && args.one? && local?(args.first) && aliases.include?(args.first.name)
              return clean_exit?(n,body,parents)
            else return false
            end
          end
        when Prism::LocalVariableWriteNode
          return false unless parent.depth.zero? && parent.value.equal?(current)
          aliases << parent.name
        when Prism::ArgumentsNode
          ret = parents[parent]
          return false unless Prism::ReturnNode===ret && parent.arguments.one?
          return clean_exit?(ret,body,parents)
        when Prism::IfNode,Prism::UnlessNode
          return false if parent.predicate.equal?(current)
        when Prism::WhenNode
          return false unless parent.statements.equal?(current)
        when Prism::CaseNode
          return false if parent.predicate.equal?(current)
        when Prism::AndNode,Prism::OrNode
          return false unless parent.right.equal?(current)
        when Prism::BeginNode
          return false if parent.ensure_clause || parent.rescue_clause || parent.else_clause
        when Prism::ParenthesesNode,Prism::ElseNode
          # Transparent.
        else return false
        end
        current = parent
      end
      false
    end

    def clean_exit?(node,body,parents)
      while (node = parents[node])
        return true if node.equal?(body)
        return false if %i[begin_node ensure_node rescue_node rescue_modifier_node def_node
          block_node lambda_node class_node module_node singleton_class_node].include?(node.type)
      end
      false
    end
  end
end
