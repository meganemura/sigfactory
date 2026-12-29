# frozen_string_literal: true

require_relative "inherited_fields"

module Chain
  class InheritedCalls < InheritedFields
    attr_reader :specialized, :attempted

    def dispatch(type,call)
      return super unless type.start_with?("::") && !call.block && !call.arguments &&
        !call.attribute_write? && @modules.dig(type.delete_prefix("::"),"class")
      return super if inherited_field(type,call.name.to_s)
      dest, = indexed_target(type,call,@locations)
      return super unless dest && dest.first != type && !dest[1]
      d = defs.fetch(dest).first
      return super unless !d.parameters && Prism::StatementsNode === d.body
      nodes = ResponseRoute.nodes(d.body)
      return super if nodes.any? do |n|
        n.type.to_s.match?(/write|target/) ||
          %i[block_node lambda_node def_node class_node module_node singleton_class_node
            rescue_node ensure_node retry_node break_node redo_node yield_node].include?(n.type) ||
          (Prism::CallNode === n && %i[eval binding local_variable_set instance_eval].include?(n.name))
      end
      key = [type,dest]
      (@attempted ||= Set.new) << key
      stack = (@active_receivers ||= Set.new)
      throw :unknown if stack.size >= 8 || !stack.add?(key)
      begin
        @needs.merge(%i[fixed_definitions body_identity ordinary_control])
        exits = (nodes.grep(Prism::ReturnNode) + [d.body.body.last]).uniq
        result = exits.reduce(Set.new) { |out,expr| out | specialized_exit(type,expr) }
        (@specialized ||= Set.new) << key
        result
      ensure
        stack.delete(key)
      end
    end

    # Keep the dynamic self local to this call. Do not install a
    # subclass-specific result on the base definition.
    def specialized_exit(type,node)
      case node
      when Prism::SelfNode then Set[type]
      when Prism::StatementsNode then specialized_exit(type,node.body.last)
      when Prism::ReturnNode
        args = node.arguments&.arguments || []
        throw :unknown if args.size > 1
        specialized_exit(type,args.first)
      when Prism::IfNode, Prism::UnlessNode
        other = Prism::IfNode === node ? node.subsequent : node.else_clause
        specialized_exit(type,node.statements) | specialized_exit(type,other)
      when Prism::ElseNode then specialized_exit(type,node.statements)
      when Prism::CallNode
        throw :unknown if node.arguments || node.block || node.safe_navigation? || node.attribute_write? ||
          %i[method_missing send public_send __send__ eval initialize].include?(node.name)
        receivers = node.receiver ? specialized_exit(type,node.receiver) : Set[type]
        receivers.reduce(Set.new) { |out,t| out | dispatch(t,node) }
      when Prism::InstanceVariableReadNode
        id = "v:#{type}#{node.name}"
        throw :unknown unless initial_fields&.key?(id) && @key.last != "initialize" && !@dynamic.include?(type)
        @needs.merge(%i[after_initialization all_stores field_identity])
        fetch_types(id)
      else
        projected_exit(node,{})
      end
    end
  end
end
