# frozen_string_literal: true

# Source candidates only. Lexical names need a dispatch premise. Unknown
# destinations are retained separately from the conditional equations.
require "prism"
require_relative "graph"
require_relative "../response"

module Chain
  class Source
    attr_reader :graph, :defs, :unknown, :parameters, :locations, :demands

    def initialize
      @graph = Graph.new
      @enabled = []
      @defs = Hash.new { |h, k| h[k] = [] }
      @unknown = []
      @locations = {}
      @demands = Hash.new { |h, k| h[k] = Set.new }
      @parameters = {}
    end

    def initialize_mode(enabled)
      @enabled = enabled
      self
    end

    def scan(node, owner = nil, eigen = false)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        raw = node.constant_path.slice
        return unless raw.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)
        owner = raw.start_with?("::") ? raw : "#{owner}::#{raw}"
        scan(node.body, owner) if node.body
      when Prism::SingletonClassNode
        scan(node.body, owner, true) if node.body && node.expression.is_a?(Prism::SelfNode)
      when Prism::DefNode
        return unless owner && (!node.receiver || node.receiver.is_a?(Prism::SelfNode))
        key = [owner, eigen || !!node.receiver, node.name.to_s]
        defs[key] << node
      when Prism::BlockNode, Prism::LambdaNode
        unknown << [:dynamic_scope, node.location.start_line]
      else
        node.compact_child_nodes.each { scan(_1, owner, eigen) }
      end
    end

    def method_id(key)
      owner, singleton, name = key
      "m:#{owner}#{singleton ? '.' : '#'}#{name}"
    end

    def parameter_id(key, name)
      owner, singleton, method = key
      "p:#{owner}##{singleton ? 'self.' : ''}#{method}(#{name})"
    end

    def field(key, name) = "v:#{key.first}#{name}"

    def origin(call, key)
      recv = call.receiver
      if !recv || recv.is_a?(Prism::SelfNode)
        [key.first, key[1], call.name.to_s]
      elsif recv.is_a?(Prism::ConstantReadNode) || recv.is_a?(Prism::ConstantPathNode)
        name = recv.slice.delete_prefix("::")
        return unless name.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
        call.name == :new ? ["::#{name}", false, "initialize"] : ["::#{name}", true, call.name.to_s]
      elsif recv.is_a?(Prism::CallNode) && recv.name == :new && !recv.safe_navigation?
        ctor = origin(recv, key)
        [ctor.first, false, call.name.to_s] if ctor && ctor.last == "initialize"
      end
    end

    def receiver_slot(expr, key)
      case expr
      when Prism::InstanceVariableReadNode
        field(key, expr.name) unless key[1]
      when Prism::LocalVariableReadNode
        id = parameter_id(key, expr.name)
        id if parameters.fetch(key, []).include?(id) && !@rebound.include?(expr.name) && expr.depth.zero?
      when Prism::CallNode
        dest = origin(expr, key)
        method_id(dest) if dest && defs.key?(dest) && dest.last != "initialize" &&
                           !expr.safe_navigation? && !expr.block && !expr.attribute_write?
      end
    end

    def edge(target, kind, key, expr, requires = [])
      attrs = case expr
              when Prism::StringNode, Prism::InterpolatedStringNode then { literal: "::String" }
              when Prism::SymbolNode then { literal: "::Symbol" }
              when Prism::IntegerNode then { literal: "::Integer" }
              when Prism::TrueNode then { literal: "true" }
              when Prism::FalseNode then { literal: "false" }
              when Prism::NilNode, nil then { literal: "nil" }
              when Prism::IfNode, Prism::UnlessNode
                return graph.add(target, kind, stop: :branch) unless @enabled.include?(:branch)
                alt = expr.is_a?(Prism::UnlessNode) ? expr.else_clause : expr.subsequent
                alt = alt.statements&.body&.last if alt.is_a?(Prism::ElseNode)
                edge(target, kind, key, expr.statements&.body&.last, requires)
                return edge(target, kind, key, alt, requires)
              when Prism::OrNode, Prism::AndNode
                return graph.add(target, kind, stop: :short_circuit) unless @enabled.include?(:short_circuit)
                edge(target, kind, key, expr.left, requires)
                return edge(target, kind, key, expr.right, requires)
              when Prism::HashNode, Prism::ArrayNode
                { stop: :container }
              when Prism::InstanceVariableOrWriteNode
                { stop: :memoization }
              when Prism::InstanceVariableWriteNode
                return edge(target, kind, key, expr.value, requires)
              when Prism::LocalVariableReadNode
                id = parameter_id(key, expr.name)
                if parameters.fetch(key, []).include?(id) && !@rebound.include?(expr.name) && expr.depth.zero?
                  { source: id }
                else
                  { stop: :local_binding }
                end
              when Prism::InstanceVariableReadNode
                if key[1]
                  { stop: :class_field }
                else
                  requires = requires + [:after_initialization, :field_identity]
                  { source: field(key, expr.name) }
                end
              when Prism::CallNode
                dest = origin(expr, key)
                if expr.safe_navigation? || expr.block || expr.attribute_write?
                  { stop: :complex_call }
                elsif !dest && @enabled.include?(:receiver) && (id = receiver_slot(expr.receiver, key))
                  requires = requires + [:dispatch, :receiver_lookup]
                  requires += [:after_initialization, :field_identity] if id.start_with?("v:")
                  { source: id, message: expr.name.to_s }
                elsif !dest
                  { stop: :receiver }
                elsif expr.name == :new && dest.last == "initialize"
                  if defs.key?(dest)
                    requires = requires + [:constant_identity, :ordinary_new]
                    { literal: dest.first }
                  else
                    { stop: :external_constructor }
                  end
                elsif defs.key?(dest) && dest.last != "initialize"
                  requires = requires + [:dispatch]
                  { source: method_id(dest) }
                else
                  { stop: :external_call }
                end
              else
                { stop: :expression }
              end
      graph.add(target, kind, **attrs, requires: requires + [:lexical_self])
    end

    def build
      defs.each do |key, nodes|
        next unless nodes.one?
        params = nodes.first.parameters
        next unless params && params.compact_child_nodes == params.requireds &&
                    params.requireds.all? { _1.is_a?(Prism::RequiredParameterNode) }
        parameters[key] = params.requireds.map { parameter_id(key, _1.name) }
      end
      defs.each do |key, nodes|
        result = method_id(key)
        locations[result] = nodes.map { _1.location.start_line }
        if !nodes.one?
          graph.add(result, :return, stop: :multiple_bodies)
          next
        end
        node = nodes.first
        parts = ResponseRoute.nodes(node)
        @rebound = parts.filter_map { _1.name if _1.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }.to_set
        complex = parts.any? { |n| !n.equal?(node) && (n.is_a?(Prism::DefNode) || n.is_a?(Prism::ClassNode) ||
          n.is_a?(Prism::ModuleNode) || n.is_a?(Prism::SingletonClassNode)) }
        if complex || (node.body && !node.body.is_a?(Prism::StatementsNode)) || parts.any? { _1.is_a?(Prism::ReturnNode) }
          graph.add(result, :return, stop: :control_flow)
        elsif key.last == "initialize"
          graph.add(result, :return, stop: :constructor_result)
        else
          edge(result, :return, key, node.body&.body&.last, [:body_identity])
        end
        parts.each do |part|
          if part.class.name.start_with?("Prism::InstanceVariable") && !part.is_a?(Prism::InstanceVariableReadNode)
            id = field(key, part.name)
            if key[1] || complex || !part.is_a?(Prism::InstanceVariableWriteNode)
              unknown << [:store, part.location.start_line]
              graph.add(id, :write, stop: :complex_store) unless key[1]
            else
              edge(id, :write, key, part.value, [:all_stores, :field_identity, :after_initialization])
            end
          end
          next unless part.is_a?(Prism::CallNode)
          if !complex && part.receiver && !part.safe_navigation? && (id = receiver_slot(part.receiver, key))
            @demands[id] << part.name.to_s
          end
          dest = origin(part, key)
          unless dest && defs.key?(dest) && !complex
            unknown << [:call, part.location.start_line]
            next
          end
          args = part.arguments&.arguments || []
          ids = parameters[dest]
          unless ids
            unknown << [:arguments, part.location.start_line] unless args.empty?
            next
          end
          ctor = dest.last == "initialize" && part.name == :new
          ids.each_with_index do |id, i|
            if part.block || part.safe_navigation? || args.size != ids.size ||
               args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) }
              graph.add(id, :pass, stop: :argument_shape)
            else
              assumptions = [:all_calls, :dispatch]
              assumptions += [:ordinary_new, :constant_identity] if ctor
              edge(id, ctor ? :new : :pass, key, args[i], assumptions)
            end
          end
        end
        node.parameters&.compact_child_nodes&.each do |param|
          next unless param.respond_to?(:name) && param.name
          id = parameter_id(key, param.name)
          graph.add(id, :pass, stop: :parameter_shape) unless parameters.key?(key)
        end
      end
      parameters.values.flatten.each { |id| graph.add(id, :pass, stop: :no_visible_call) unless graph.rows.key?(id) }
      graph.rows.values.flatten.filter_map(&:source).uniq.each do |id|
        graph.add(id, :write, stop: :no_visible_write) unless graph.rows.key?(id)
      end
      graph
    end
  end
end
